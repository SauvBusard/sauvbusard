use super::util::*;
use crate::app::AppState;
use crate::auth::extract::{ApiJson, AuthUser, MeUser};
use crate::domain::actor::Actor;
use crate::domain::spec::valid_id;
use crate::error::{ApiError, ApiResult, FieldError};
use crate::moderation::guard::media_visible;
use crate::moderation::{COMMENT_MAX, MAX_BLOCKS, REASONS, REPORTS_PER_DAY, Target};
use crate::trash::{self, Kind};
use axum::Json;
use axum::extract::{Path, Query, State};
use axum::http::StatusCode;
use axum::response::{IntoResponse, Response};
use chrono::Duration;
use serde::Deserialize;
use serde_json::{Value, json};
use sqlx::{Row, SqliteConnection};

pub fn report_json(r: &sqlx::sqlite::SqliteRow) -> Value {
    json!({
        "id": r.get::<String, _>("id"),
        "target_type": r.get::<String, _>("target_type"),
        "target_id": r.get::<String, _>("target_id"),
        "reason": r.get::<String, _>("reason"),
        "comment": r.get::<Option<String>, _>("comment"),
        "status": r.get::<String, _>("status"),
        "created_at": r.get::<String, _>("created_at"),
        "resolved_at": r.get::<Option<String>, _>("resolved_at"),
    })
}

#[derive(Deserialize)]
pub struct ReportReq {
    id: String,
    target_type: String,
    target_id: String,
    reason: String,
    comment: Option<String>,
}

pub struct Found {
    pub author: Option<String>,
}

pub async fn find_target(
    conn: &mut SqliteConnection,
    viewer: &Actor,
    target: Target,
    id: &str,
) -> ApiResult<Option<Found>> {
    let author: Option<Option<String>> = match target {
        Target::Observation | Target::Nest => {
            let table = if target == Target::Nest {
                "nests"
            } else {
                "observations"
            };
            sqlx::query_scalar(sqlx::AssertSqlSafe(format!(
                "SELECT author_id FROM {table} WHERE id = ? AND deleted_at IS NULL"
            )))
            .bind(id)
            .fetch_optional(&mut *conn)
            .await?
        }
        Target::Photo | Target::Video => {
            let kind = target.trash_kind().unwrap_or(Kind::Photo);
            let Some(loc) = trash::locate(conn, kind, id).await? else {
                return Ok(None);
            };
            if loc.deleted_at.is_some() || loc.parent_deleted_at.is_some() {
                return Ok(None);
            }
            if target == Target::Video {
                let ready: i64 = sqlx::query_scalar(
                    "SELECT COUNT(*) FROM videos WHERE id = ? AND status = 'ready'",
                )
                .bind(id)
                .fetch_one(&mut *conn)
                .await?;
                if ready == 0 {
                    return Ok(None);
                }
            }
            if !media_visible(conn, viewer, target, id).await? {
                return Ok(None);
            }
            Some(loc.author_id)
        }
        Target::User => sqlx::query_scalar::<_, String>(
            "SELECT id FROM users WHERE id = ? AND deletion_due_at IS NULL",
        )
        .bind(id)
        .fetch_optional(&mut *conn)
        .await?
        .map(Some),
    };
    Ok(author.map(|author| Found { author }))
}

pub async fn create(
    State(state): State<AppState>,
    AuthUser(actor): AuthUser,
    ApiJson(req): ApiJson<ReportReq>,
) -> ApiResult<Response> {
    let mut errors = Vec::new();
    if !valid_id(&req.id) {
        errors.push(FieldError::new("id", "must be a lowercase UUID"));
    }
    if !valid_id(&req.target_id) {
        errors.push(FieldError::new("target_id", "must be a lowercase UUID"));
    }
    let target = Target::parse(&req.target_type);
    if target.is_none() {
        errors.push(FieldError::new("target_type", "unknown target type"));
    }
    if !REASONS.iter().any(|(c, _)| *c == req.reason) {
        errors.push(FieldError::new("reason", "unknown reason"));
    }
    let comment = req
        .comment
        .as_deref()
        .map(str::trim)
        .filter(|c| !c.is_empty())
        .map(str::to_string);
    if comment
        .as_ref()
        .is_some_and(|c| c.chars().count() > COMMENT_MAX)
    {
        errors.push(FieldError::new(
            "comment",
            format!("at most {COMMENT_MAX} characters"),
        ));
    }
    if req.reason == "other" && comment.is_none() {
        errors.push(FieldError::new("comment", "required for the reason other"));
    }
    let target = match target {
        Some(t) if errors.is_empty() => t,
        _ => return Err(ApiError::validation(errors)),
    };
    let mut tx = state.pool.begin_with("BEGIN IMMEDIATE").await?;
    if let Some(row) = sqlx::query("SELECT * FROM reports WHERE id = ?")
        .bind(&req.id)
        .fetch_optional(&mut *tx)
        .await?
    {
        if row.get::<Option<String>, _>("reporter_id").as_deref() != Some(actor.id.as_str()) {
            return Err(ApiError::invalid("id", "already used"));
        }
        return Ok((StatusCode::OK, Json(report_json(&row))).into_response());
    }
    let found = find_target(&mut tx, &actor, target, &req.target_id)
        .await?
        .ok_or_else(ApiError::not_found)?;
    let own = match target {
        Target::User => req.target_id == actor.id,
        _ => actor.is_author(found.author.as_deref()),
    };
    if own {
        return Err(ApiError::invalid(
            "target_id",
            "you cannot report your own content or yourself",
        ));
    }
    if let Some(row) = sqlx::query(
        "SELECT * FROM reports WHERE reporter_id = ? AND target_type = ? AND target_id = ? AND status = 'open'",
    )
    .bind(&actor.id)
    .bind(target.as_str())
    .bind(&req.target_id)
    .fetch_optional(&mut *tx)
    .await?
    {
        return Ok((StatusCode::OK, Json(report_json(&row))).into_response());
    }
    let recent: i64 =
        sqlx::query_scalar("SELECT COUNT(*) FROM reports WHERE reporter_id = ? AND created_at > ?")
            .bind(&actor.id)
            .bind(state.clock.stamp_in(Duration::hours(-24)))
            .fetch_one(&mut *tx)
            .await?;
    if recent >= REPORTS_PER_DAY {
        return Err(ApiError::rate_limited(3600));
    }
    let author = match target {
        Target::User => Some(req.target_id.clone()),
        _ => found.author,
    };
    sqlx::query(
        "INSERT INTO reports (id, reporter_id, target_type, target_id, target_author_id, reason, comment, status, created_at)
         VALUES (?, ?, ?, ?, ?, ?, ?, 'open', ?)",
    )
    .bind(&req.id)
    .bind(&actor.id)
    .bind(target.as_str())
    .bind(&req.target_id)
    .bind(author)
    .bind(&req.reason)
    .bind(comment)
    .bind(state.clock.stamp())
    .execute(&mut *tx)
    .await?;
    let row = sqlx::query("SELECT * FROM reports WHERE id = ?")
        .bind(&req.id)
        .fetch_one(&mut *tx)
        .await?;
    tx.commit().await?;
    Ok((StatusCode::CREATED, Json(report_json(&row))).into_response())
}

pub async fn list_mine(
    State(state): State<AppState>,
    MeUser(actor): MeUser,
    Query(p): Query<Params>,
) -> ApiResult<Json<Value>> {
    let lim = limit(&p, 50, 200)?;
    let cursor = pair_cursor(&p)?;
    let mut qb =
        sqlx::QueryBuilder::<sqlx::Sqlite>::new("SELECT * FROM reports WHERE reporter_id = ");
    qb.push_bind(actor.id.clone());
    if let Some((at, id)) = &cursor {
        qb.push(" AND (created_at, id) < (")
            .push_bind(at.clone())
            .push(", ")
            .push_bind(id.clone())
            .push(")");
    }
    qb.push(" ORDER BY created_at DESC, id DESC LIMIT ")
        .push_bind(lim + 1);
    let rows = qb.build().fetch_all(&state.pool).await?;
    let more = rows.len() as i64 > lim;
    let kept: Vec<_> = rows.iter().take(lim as usize).collect();
    let next = kept
        .last()
        .filter(|_| more)
        .map(|r| (r.get::<String, _>("created_at"), r.get::<String, _>("id")));
    Ok(Json(page(
        kept.into_iter().map(report_json).collect(),
        next,
    )))
}

fn block_json(r: &sqlx::sqlite::SqliteRow) -> Value {
    json!({
        "user_id": r.get::<String, _>("blocked_id"),
        "pseudonym": r.get::<Option<String>, _>("pseudonym"),
        "created_at": r.get::<String, _>("created_at"),
    })
}

const BLOCK_SELECT: &str = "SELECT b.blocked_id, b.created_at, CASE WHEN u.deletion_due_at IS NULL THEN u.pseudonym END AS pseudonym
    FROM user_blocks b LEFT JOIN users u ON u.id = b.blocked_id";

pub async fn list_blocks(
    State(state): State<AppState>,
    MeUser(actor): MeUser,
) -> ApiResult<Json<Value>> {
    let rows = sqlx::query(sqlx::AssertSqlSafe(format!(
        "{BLOCK_SELECT} WHERE b.blocker_id = ? ORDER BY b.created_at DESC, b.blocked_id"
    )))
    .bind(&actor.id)
    .fetch_all(&state.pool)
    .await?;
    Ok(Json(Value::Array(rows.iter().map(block_json).collect())))
}

pub async fn block(
    State(state): State<AppState>,
    AuthUser(actor): AuthUser,
    Path(id): Path<String>,
) -> ApiResult<Json<Value>> {
    if id == actor.id {
        return Err(ApiError::invalid("user_id", "you cannot hide yourself"));
    }
    let mut tx = state.pool.begin_with("BEGIN IMMEDIATE").await?;
    let exists: i64 = sqlx::query_scalar("SELECT COUNT(*) FROM users WHERE id = ?")
        .bind(&id)
        .fetch_one(&mut *tx)
        .await?;
    if exists == 0 {
        return Err(ApiError::not_found());
    }
    let already: i64 = sqlx::query_scalar(
        "SELECT COUNT(*) FROM user_blocks WHERE blocker_id = ? AND blocked_id = ?",
    )
    .bind(&actor.id)
    .bind(&id)
    .fetch_one(&mut *tx)
    .await?;
    if already == 0 {
        let total: i64 =
            sqlx::query_scalar("SELECT COUNT(*) FROM user_blocks WHERE blocker_id = ?")
                .bind(&actor.id)
                .fetch_one(&mut *tx)
                .await?;
        if total >= MAX_BLOCKS {
            return Err(ApiError::invalid(
                "user_id",
                &format!("at most {MAX_BLOCKS} hidden users"),
            ));
        }
        sqlx::query(
            "INSERT INTO user_blocks (blocker_id, blocked_id, created_at) VALUES (?, ?, ?)",
        )
        .bind(&actor.id)
        .bind(&id)
        .bind(state.clock.stamp())
        .execute(&mut *tx)
        .await?;
    }
    sqlx::query("DELETE FROM endorsements WHERE endorser_id = ? AND user_id = ?")
        .bind(&actor.id)
        .bind(&id)
        .execute(&mut *tx)
        .await?;
    let row = sqlx::query(sqlx::AssertSqlSafe(format!(
        "{BLOCK_SELECT} WHERE b.blocker_id = ? AND b.blocked_id = ?"
    )))
    .bind(&actor.id)
    .bind(&id)
    .fetch_one(&mut *tx)
    .await?;
    tx.commit().await?;
    Ok(Json(block_json(&row)))
}

pub async fn unblock(
    State(state): State<AppState>,
    AuthUser(actor): AuthUser,
    Path(id): Path<String>,
) -> ApiResult<StatusCode> {
    sqlx::query("DELETE FROM user_blocks WHERE blocker_id = ? AND blocked_id = ?")
        .bind(&actor.id)
        .bind(&id)
        .execute(&state.pool)
        .await?;
    Ok(StatusCode::NO_CONTENT)
}

#[derive(Deserialize)]
pub struct TermsReq {
    accepted_terms_version: String,
}

pub async fn accept_terms(
    State(state): State<AppState>,
    MeUser(actor): MeUser,
    ApiJson(req): ApiJson<TermsReq>,
) -> ApiResult<StatusCode> {
    if req.accepted_terms_version != state.config.terms_version {
        return Err(
            ApiError::code(StatusCode::UNPROCESSABLE_ENTITY, "consent_version_mismatch")
                .detail(format!("current version is {}", state.config.terms_version)),
        );
    }
    let mut conn = state.pool.acquire().await?;
    record_terms(
        &mut conn,
        &actor.id,
        &req.accepted_terms_version,
        &state.clock.stamp(),
    )
    .await?;
    Ok(StatusCode::NO_CONTENT)
}

pub async fn record_terms(
    conn: &mut SqliteConnection,
    user_id: &str,
    version: &str,
    at: &str,
) -> Result<(), sqlx::Error> {
    sqlx::query(
        "INSERT OR IGNORE INTO terms_acceptances (user_id, terms_version, accepted_at) VALUES (?, ?, ?)",
    )
    .bind(user_id)
    .bind(version)
    .bind(at)
    .execute(conn)
    .await?;
    Ok(())
}
