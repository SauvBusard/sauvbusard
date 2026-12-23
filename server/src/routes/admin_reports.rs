use super::admin_users::{Decision, Moderated, apply_decision};
use super::util::*;
use crate::app::AppState;
use crate::auth::accounts::{admin_event, moderation_event};
use crate::auth::extract::{ApiJson, AuthUser};
use crate::domain::spec::valid_id;
use crate::error::{ApiError, ApiResult, FieldError};
use crate::moderation::{REASONS, Target, reason_label, under_review};
use crate::trash::{label, trash_row};
use axum::Json;
use axum::extract::{Query, State};
use serde::Deserialize;
use serde_json::{Value, json};
use sqlx::{Row, SqliteConnection};

const NOTE_MAX: usize = 280;

async fn describe(
    conn: &mut SqliteConnection,
    target: Target,
    id: &str,
) -> Result<(String, Option<String>), sqlx::Error> {
    let gone = || ("Contenu effacé".to_string(), None);
    Ok(match target {
        Target::Observation => {
            let row = sqlx::query("SELECT species, observed_at FROM observations WHERE id = ?")
                .bind(id)
                .fetch_optional(&mut *conn)
                .await?;
            row.map_or_else(gone, |r| {
                (
                    label(
                        "observation",
                        Some(&r.get::<String, _>("species")),
                        &r.get::<String, _>("observed_at"),
                    ),
                    None,
                )
            })
        }
        Target::Nest => {
            let row = sqlx::query("SELECT species, season_year FROM nests WHERE id = ?")
                .bind(id)
                .fetch_optional(&mut *conn)
                .await?;
            row.map_or_else(gone, |r| {
                (
                    label(
                        "nest",
                        Some(&r.get::<String, _>("species")),
                        &r.get::<i64, _>("season_year").to_string(),
                    ),
                    None,
                )
            })
        }
        Target::Photo | Target::Video => {
            let table = if target == Target::Photo {
                "photos"
            } else {
                "videos"
            };
            let at: Option<String> = sqlx::query_scalar(sqlx::AssertSqlSafe(format!(
                "SELECT created_at FROM {table} WHERE id = ?"
            )))
            .bind(id)
            .fetch_optional(&mut *conn)
            .await?;
            at.map_or_else(gone, |at| {
                let kind = target.as_str();
                let thumb = if target == Target::Photo {
                    format!("/api/v1/photos/{id}?size=thumb")
                } else {
                    format!("/api/v1/videos/{id}/poster?size=thumb")
                };
                (label(kind, None, &at), Some(thumb))
            })
        }
        Target::User => {
            let p: Option<String> = sqlx::query_scalar("SELECT pseudonym FROM users WHERE id = ?")
                .bind(id)
                .fetch_optional(&mut *conn)
                .await?;
            p.map_or_else(gone, |p| (format!("Utilisateur {p}"), None))
        }
    })
}

async fn group_json(
    conn: &mut SqliteConnection,
    target: Target,
    id: &str,
    status: &str,
    resolved_at: Option<&str>,
) -> Result<Value, sqlx::Error> {
    let rows = sqlx::query(
        "SELECT r.id, r.reporter_id, r.reason, r.comment, r.created_at, r.resolved_at, r.resolution, r.target_author_id, u.pseudonym AS reporter_pseudonym
         FROM reports r LEFT JOIN users u ON u.id = r.reporter_id
         WHERE r.target_type = ?1 AND r.target_id = ?2 AND r.status = ?3 AND (?4 IS NULL OR r.resolved_at = ?4)
         ORDER BY r.created_at, r.id",
    )
    .bind(target.as_str())
    .bind(id)
    .bind(status)
    .bind(resolved_at)
    .fetch_all(&mut *conn)
    .await?;
    let author: Option<String> = rows
        .iter()
        .find_map(|r| r.get::<Option<String>, _>("target_author_id"));
    let author_pseudonym: Option<String> = match &author {
        Some(a) => {
            sqlx::query_scalar(
                "SELECT pseudonym FROM users WHERE id = ? AND deletion_due_at IS NULL",
            )
            .bind(a)
            .fetch_optional(&mut *conn)
            .await?
        }
        None => None,
    };
    let open_count: i64 = sqlx::query_scalar(
        "SELECT COUNT(*) FROM reports WHERE target_type = ? AND target_id = ? AND status = 'open'",
    )
    .bind(target.as_str())
    .bind(id)
    .fetch_one(&mut *conn)
    .await?;
    let (target_label, target_url_thumb) = describe(conn, target, id).await?;
    let review = under_review(conn, target, id).await?;
    let first = rows
        .first()
        .map(|r| r.get::<String, _>("created_at"))
        .unwrap_or_default();
    let closed = rows
        .iter()
        .filter_map(|r| {
            Some((
                r.get::<Option<String>, _>("resolved_at")?,
                r.get::<Option<String>, _>("resolution")?,
            ))
        })
        .max_by(|a, b| a.0.cmp(&b.0));
    let (resolved_at, decision) = closed.unzip();
    Ok(json!({
        "target_type": target.as_str(),
        "target_id": id,
        "target_author_id": author,
        "target_author_pseudonym": author_pseudonym,
        "target_label": target_label,
        "target_url_thumb": target_url_thumb,
        "under_review": review,
        "status": status,
        "open_count": open_count,
        "first_reported_at": first,
        "decision": decision,
        "resolved_at": resolved_at,
        "reports": rows.iter().map(|r| json!({
            "id": r.get::<String, _>("id"),
            "reporter_id": r.get::<Option<String>, _>("reporter_id"),
            "reporter_pseudonym": r.get::<Option<String>, _>("reporter_pseudonym"),
            "reason": r.get::<String, _>("reason"),
            "comment": r.get::<Option<String>, _>("comment"),
            "created_at": r.get::<String, _>("created_at"),
        })).collect::<Vec<_>>(),
    }))
}

pub async fn list(
    State(state): State<AppState>,
    AuthUser(actor): AuthUser,
    Query(p): Query<Params>,
) -> ApiResult<Json<Value>> {
    actor.require_admin_session()?;
    let status = match p.get("status").map(String::as_str) {
        None => "open",
        Some(s @ ("open" | "dismissed" | "actioned")) => s,
        Some(_) => {
            return Err(ApiError::invalid(
                "status",
                "must be open, dismissed or actioned",
            ));
        }
    };
    let lim = limit(&p, 50, 200)?;
    let cursor = pair_cursor(&p)?;
    let open = status == "open";
    let key = if open {
        "MIN(created_at)"
    } else {
        "MAX(resolved_at)"
    };
    let (cmp, dir) = if open { (">", "ASC") } else { ("<", "DESC") };
    let mut qb = sqlx::QueryBuilder::<sqlx::Sqlite>::new(format!(
        "SELECT target_type, target_id, {key} AS sort_key FROM reports WHERE status = "
    ));
    qb.push_bind(status);
    qb.push(" GROUP BY target_type, target_id");
    if let Some((at, id)) = &cursor {
        qb.push(format!(
            " HAVING ({key}, target_type || ':' || target_id) {cmp} ("
        ))
        .push_bind(at.clone())
        .push(", ")
        .push_bind(id.clone())
        .push(")");
    }
    qb.push(format!(
        " ORDER BY sort_key {dir}, target_type || ':' || target_id {dir} LIMIT "
    ))
    .push_bind(lim + 1);
    let rows = qb.build().fetch_all(&state.pool).await?;
    let more = rows.len() as i64 > lim;
    let mut conn = state.pool.acquire().await?;
    let mut items = Vec::new();
    let mut last = None;
    for r in rows.iter().take(lim as usize) {
        let t: String = r.get("target_type");
        let id: String = r.get("target_id");
        let Some(target) = Target::parse(&t) else {
            continue;
        };
        items.push(group_json(&mut conn, target, &id, status, None).await?);
        last = Some((r.get::<String, _>("sort_key"), format!("{t}:{id}")));
    }
    Ok(Json(page(items, last.filter(|_| more))))
}

#[derive(Deserialize)]
pub struct ResolveReq {
    target_type: String,
    target_id: String,
    decision: String,
    reason: String,
    note: Option<String>,
}

pub async fn resolve(
    State(state): State<AppState>,
    AuthUser(actor): AuthUser,
    ApiJson(req): ApiJson<ResolveReq>,
) -> ApiResult<Json<Value>> {
    actor.require_admin_session()?;
    let mut errors = Vec::new();
    let target = Target::parse(&req.target_type);
    if target.is_none() {
        errors.push(FieldError::new("target_type", "unknown target type"));
    }
    if !valid_id(&req.target_id) {
        errors.push(FieldError::new("target_id", "must be a lowercase UUID"));
    }
    if !["dismiss", "trash", "suspend", "trash_and_suspend"].contains(&req.decision.as_str()) {
        errors.push(FieldError::new("decision", "unknown decision"));
    }
    if !REASONS.iter().any(|(c, _)| *c == req.reason) {
        errors.push(FieldError::new("reason", "unknown reason"));
    }
    let note = req
        .note
        .as_deref()
        .map(str::trim)
        .filter(|n| !n.is_empty())
        .map(str::to_string);
    if note.as_ref().is_some_and(|n| n.chars().count() > NOTE_MAX) {
        errors.push(FieldError::new(
            "note",
            format!("at most {NOTE_MAX} characters"),
        ));
    }
    let target = match target {
        Some(t) if errors.is_empty() => t,
        _ => return Err(ApiError::validation(errors)),
    };
    let trashes = req.decision == "trash" || req.decision == "trash_and_suspend";
    let suspends = req.decision == "suspend" || req.decision == "trash_and_suspend";
    if trashes && target == Target::User {
        return Err(ApiError::invalid(
            "decision",
            "a user cannot be moved to the trash",
        ));
    }
    let mut tx = state.pool.begin_with("BEGIN IMMEDIATE").await?;
    crate::history::begin(
        &mut tx,
        &actor,
        crate::history::VIA_ADMIN,
        &state.clock.stamp(),
    )
    .await?;
    let authors: Vec<Option<String>> = sqlx::query_scalar(
        "SELECT target_author_id FROM reports WHERE target_type = ? AND target_id = ? AND status = 'open'",
    )
    .bind(target.as_str())
    .bind(&req.target_id)
    .fetch_all(&mut *tx)
    .await?;
    if authors.is_empty() {
        return Err(ApiError::not_found());
    }
    let author = authors.into_iter().flatten().next();
    let at = state.clock.stamp();
    let mut trashed = false;
    if trashes && let Some(kind) = target.trash_kind() {
        trashed = trash_row(&mut tx, kind, &req.target_id, &at).await?;
    }
    let mut suspended = false;
    if suspends {
        let Some(author_id) = author.as_deref() else {
            return Err(ApiError::invalid(
                "target_id",
                "the author no longer exists",
            ));
        };
        if author_id == actor.id {
            return Err(ApiError::forbidden("forbidden"));
        }
        let status: Option<String> = sqlx::query_scalar("SELECT status FROM users WHERE id = ?")
            .bind(author_id)
            .fetch_optional(&mut *tx)
            .await?;
        if status.as_deref() == Some("active") {
            let statement = format!("Règles de la communauté : {}", reason_label(&req.reason));
            apply_decision(
                &mut tx,
                &actor,
                author_id,
                Decision::Suspend,
                Some(&statement),
                &at,
                Some(&Moderated {
                    reason: &req.reason,
                    target: (target.as_str(), &req.target_id),
                }),
                false,
            )
            .await?;
            suspended = true;
        }
    }
    let (status, resolution) = match req.decision.as_str() {
        "dismiss" => ("dismissed", "dismiss"),
        d => ("actioned", d),
    };
    sqlx::query(
        "UPDATE reports SET status = ?, resolved_at = ?, resolved_by = ?, resolution = ?
         WHERE target_type = ? AND target_id = ? AND status = 'open'",
    )
    .bind(status)
    .bind(&at)
    .bind(&actor.id)
    .bind(resolution)
    .bind(target.as_str())
    .bind(&req.target_id)
    .execute(&mut *tx)
    .await?;
    if status == "actioned"
        && let Some(author_id) = author.as_deref()
        && author_id != actor.id
    {
        moderation_event(
            &mut tx,
            author_id,
            "content_moderated",
            &actor.id,
            &at,
            &req.reason,
            (target.as_str(), &req.target_id),
        )
        .await?;
    }
    admin_event(
        &mut tx,
        (&actor.id, &actor.pseudonym),
        if status == "dismissed" {
            "report_dismissed"
        } else {
            "report_actioned"
        },
        (target.as_str(), &req.target_id),
        &json!({
            "decision": req.decision,
            "reason": req.reason,
            "note": note,
            "author_id": author,
            "trashed": trashed,
            "suspended": suspended,
        }),
        &at,
    )
    .await?;
    let group = group_json(&mut tx, target, &req.target_id, status, Some(&at)).await?;
    crate::history::commit(tx).await?;
    if trashed {
        crate::stats::clear_cache();
    }
    Ok(Json(group))
}
