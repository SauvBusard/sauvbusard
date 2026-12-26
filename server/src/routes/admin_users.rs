use super::util::*;
use crate::app::AppState;
use crate::auth::accounts::{self, admin_event, event, issue_reset_code, reset_totp};
use crate::auth::extract::{ApiJson, AuthUser};
use crate::domain::actor::{Actor, Role};
use crate::domain::time;
use crate::error::{ApiError, ApiResult};
use axum::Json;
use axum::extract::{Path, Query, State};
use axum::http::StatusCode;
use chrono::Duration;
use serde_json::{Value, json};
use sqlx::{Row, SqliteConnection};

pub const BULK_MAX: usize = 200;
pub const INACTIVE_DAYS: i64 = 365;
pub const PENDING_STALE_DAYS: i64 = 14;
pub const NEVER_SYNCED_DAYS: i64 = 30;
const REASON_MAX: usize = 280;

pub const USER_SELECT: &str = "SELECT u.id, u.pseudonym, u.display_name, u.first_name, u.last_name, u.email, u.resubmitted_at, u.role, u.status, u.status_reason, u.registration_note,
    u.created_at, u.status_changed_at, u.last_seen_at, u.last_sync_at, u.deletion_due_at,
    u.totp_enabled_at IS NOT NULL AS totp_enabled,
    u.membership_card_state, u.membership_card_submitted_at, u.membership_card_resubmit_reason,
    u.membership_card_requested_at, u.membership_card_verified_at,
    u.membership_card_key IS NOT NULL AS card_file_stored, u.staff, u.national_volunteer_id,
    (SELECT v.pseudonym FROM users v WHERE v.id = u.membership_card_verified_by) AS verified_by_pseudonym,
    (SELECT COUNT(*) FROM observations o WHERE o.author_id = u.id AND o.deleted_at IS NULL) AS observation_count,
    (SELECT COUNT(*) FROM nests n WHERE n.author_id = u.id AND n.deleted_at IS NULL) AS nest_count,
    (SELECT COALESCE(SUM(p.bytes), 0) FROM photos p WHERE p.author_id = u.id)
      + (SELECT COALESCE(SUM(v.bytes + v.poster_bytes), 0) FROM videos v WHERE v.author_id = u.id) AS media_bytes
    FROM users u";

pub fn dead_condition(kind: &str) -> Option<&'static str> {
    match kind {
        "inactive" => Some("last_seen_at <"),
        "pending_stale" => Some("status = 'pending' AND created_at <"),
        "never_synced" => Some(
            "status = 'active' AND last_sync_at IS NULL AND COALESCE(status_changed_at, created_at) <",
        ),
        _ => None,
    }
}

pub fn dead_cutoff(kind: &str, now: chrono::DateTime<chrono::Utc>) -> String {
    let days = match kind {
        "inactive" => INACTIVE_DAYS,
        "pending_stale" => PENDING_STALE_DAYS,
        _ => NEVER_SYNCED_DAYS,
    };
    time::fmt(now - Duration::days(days))
}

async fn user_json(
    conn: &mut SqliteConnection,
    r: &sqlx::sqlite::SqliteRow,
) -> Result<Value, sqlx::Error> {
    let id: String = r.get("id");
    let role: String = r.get("role");
    let sectors: Vec<String> = if Role::parse(&role).can_hold_sectors() {
        sqlx::query_scalar(
            "SELECT sector_id FROM sector_coordinators WHERE user_id = ? ORDER BY sector_id",
        )
        .bind(&id)
        .fetch_all(conn)
        .await?
    } else {
        Vec::new()
    };
    Ok(json!({
        "id": id,
        "pseudonym": r.get::<String, _>("pseudonym"),
        "display_name": r.get::<Option<String>, _>("display_name"),
        "first_name": r.get::<Option<String>, _>("first_name"),
        "last_name": r.get::<Option<String>, _>("last_name"),
        "email": r.get::<Option<String>, _>("email"),
        "resubmitted_at": r.get::<Option<String>, _>("resubmitted_at"),
        "role": role,
        "status": r.get::<String, _>("status"),
        "status_reason": r.get::<Option<String>, _>("status_reason"),
        "registration_note": r.get::<Option<String>, _>("registration_note"),
        "created_at": r.get::<String, _>("created_at"),
        "status_changed_at": r.get::<Option<String>, _>("status_changed_at"),
        "last_seen_at": r.get::<String, _>("last_seen_at"),
        "last_sync_at": r.get::<Option<String>, _>("last_sync_at"),
        "observation_count": r.get::<i64, _>("observation_count"),
        "nest_count": r.get::<i64, _>("nest_count"),
        "media_bytes": r.get::<i64, _>("media_bytes"),
        "totp_enabled": r.get::<i64, _>("totp_enabled") == 1,
        "coordinator_sector_ids": sectors,
        "deletion_due_at": r.get::<Option<String>, _>("deletion_due_at"),
        "staff": r.get::<i64, _>("staff") != 0,
        "membership_card": super::membership_card::admin_card_json(r),
        "national_volunteer_id": r.get::<Option<String>, _>("national_volunteer_id"),
    }))
}

pub async fn load_user(conn: &mut SqliteConnection, id: &str) -> ApiResult<Option<Value>> {
    let row = sqlx::query(sqlx::AssertSqlSafe(format!("{USER_SELECT} WHERE u.id = ?")))
        .bind(id)
        .fetch_optional(&mut *conn)
        .await?;
    match row {
        Some(r) => Ok(Some(user_json(conn, &r).await?)),
        None => Ok(None),
    }
}

fn escape_like(s: &str) -> String {
    s.replace('\\', "\\\\")
        .replace('%', "\\%")
        .replace('_', "\\_")
}

pub async fn list(
    State(state): State<AppState>,
    AuthUser(actor): AuthUser,
    Query(p): Query<Params>,
) -> ApiResult<Json<Value>> {
    actor.require_admin_session()?;
    let lim = limit(&p, 100, 500)?;
    let status = list_of(
        &p,
        "status",
        &["pending", "active", "rejected", "suspended"],
    )?;
    let role = list_of(
        &p,
        "role",
        &["observer", "confirmed_observer", "data_manager", "admin"],
    )?;
    let dead = list_of(&p, "dead", &["inactive", "pending_stale", "never_synced"])?;
    if status.len() > 1 || role.len() > 1 || dead.len() > 1 {
        return Err(ApiError::invalid("status", "a single value is expected"));
    }
    let sort = p.get("sort").map_or("created_at", String::as_str);
    if !["created_at", "last_seen_at", "media_bytes", "pseudonym"].contains(&sort) {
        return Err(ApiError::invalid(
            "sort",
            "must be created_at, last_seen_at, media_bytes or pseudonym",
        ));
    }
    let card = list_of(
        &p,
        "membership_card",
        &[
            "not_required",
            "missing",
            "submitted",
            "verified",
            "requested",
        ],
    )?;
    if card.len() > 1 {
        return Err(ApiError::invalid(
            "membership_card",
            "a single value is expected",
        ));
    }
    let cursor = pair_cursor(&p)?;
    let mut qb = sqlx::QueryBuilder::<sqlx::Sqlite>::new(format!(
        "SELECT * FROM ({USER_SELECT}) u WHERE 1 = 1"
    ));
    if let Some(s) = status.first() {
        qb.push(" AND u.status = ").push_bind(s.clone());
    }
    if let Some(r) = role.first() {
        qb.push(" AND u.role = ").push_bind(r.clone());
    }
    if let Some(c) = card.first() {
        qb.push(" AND u.membership_card_state = ")
            .push_bind(c.clone());
    }
    if let Some(cond) = dead.first().and_then(|d| dead_condition(d).map(|c| (d, c))) {
        qb.push(" AND (")
            .push(cond.1)
            .push(" ")
            .push_bind(dead_cutoff(cond.0, state.clock.now()))
            .push(")");
    }
    if let Some(q) = p.get("q").map(|q| q.trim()).filter(|q| !q.is_empty()) {
        let pattern = format!("%{}%", escape_like(q));
        qb.push(" AND (u.pseudonym LIKE ")
            .push_bind(pattern.clone());
        for col in ["display_name", "first_name", "last_name", "email"] {
            qb.push(format!(" ESCAPE '\\' OR u.{col} LIKE "))
                .push_bind(pattern.clone());
        }
        qb.push(" ESCAPE '\\')");
    }
    if let Some((key, id)) = &cursor {
        match sort {
            "media_bytes" => {
                let key: i64 = key
                    .parse()
                    .map_err(|_| ApiError::invalid("cursor", "invalid cursor"))?;
                qb.push(" AND (u.media_bytes, u.id) < (")
                    .push_bind(key)
                    .push(", ")
                    .push_bind(id.clone())
                    .push(")");
            }
            "pseudonym" => {
                qb.push(" AND (u.pseudonym, u.id) > (")
                    .push_bind(key.clone())
                    .push(", ")
                    .push_bind(id.clone())
                    .push(")");
            }
            col => {
                qb.push(format!(" AND (u.{col}, u.id) < ("))
                    .push_bind(key.clone())
                    .push(", ")
                    .push_bind(id.clone())
                    .push(")");
            }
        }
    }
    qb.push(match sort {
        "pseudonym" => " ORDER BY u.pseudonym ASC, u.id ASC",
        "media_bytes" => " ORDER BY u.media_bytes DESC, u.id DESC",
        "last_seen_at" => " ORDER BY u.last_seen_at DESC, u.id DESC",
        _ => " ORDER BY u.created_at DESC, u.id DESC",
    });
    qb.push(" LIMIT ").push_bind(lim + 1);
    let mut conn = state.pool.acquire().await?;
    let rows = qb.build().fetch_all(&mut *conn).await?;
    let more = rows.len() as i64 > lim;
    let mut items = Vec::new();
    let mut last = None;
    for r in rows.iter().take(lim as usize) {
        items.push(user_json(&mut conn, r).await?);
        let key = match sort {
            "media_bytes" => r.get::<i64, _>("media_bytes").to_string(),
            "pseudonym" => r.get::<String, _>("pseudonym"),
            col => r.get::<String, _>(col),
        };
        last = Some((key, r.get::<String, _>("id")));
    }
    Ok(Json(page(items, if more { last } else { None })))
}

pub async fn get(
    State(state): State<AppState>,
    AuthUser(actor): AuthUser,
    Path(id): Path<String>,
) -> ApiResult<Json<Value>> {
    actor.require_admin_session()?;
    let mut conn = state.pool.acquire().await?;
    load_user(&mut conn, &id)
        .await?
        .map(Json)
        .ok_or_else(ApiError::not_found)
}

fn clean_reason(reason: Option<&str>) -> ApiResult<Option<String>> {
    let Some(r) = reason.map(str::trim).filter(|r| !r.is_empty()) else {
        return Ok(None);
    };
    if r.chars().count() > REASON_MAX {
        return Err(ApiError::invalid("reason", "at most 280 characters"));
    }
    Ok(Some(r.to_string()))
}

fn reason_required() -> ApiError {
    ApiError::invalid("reason", "a reason is required to reject an account")
}

pub(super) fn not_on_oneself(actor: &Actor, id: &str) -> ApiResult<()> {
    if actor.id == id {
        Err(ApiError::forbidden("forbidden"))
    } else {
        Ok(())
    }
}

#[derive(Clone, Copy, PartialEq, Eq)]
pub(crate) enum Decision {
    Approve(Role),
    Reject,
    Suspend,
    Reactivate,
}

pub(crate) struct Moderated<'a> {
    pub reason: &'a str,
    pub target: (&'a str, &'a str),
}

#[allow(clippy::too_many_arguments)]
pub(crate) async fn apply_decision(
    conn: &mut SqliteConnection,
    actor: &Actor,
    id: &str,
    decision: Decision,
    reason: Option<&str>,
    at: &str,
    moderated: Option<&Moderated<'_>>,
    card_required: bool,
) -> ApiResult<()> {
    let current: String = sqlx::query_scalar("SELECT status FROM users WHERE id = ?")
        .bind(id)
        .fetch_optional(&mut *conn)
        .await?
        .ok_or_else(ApiError::not_found)?;
    let allowed = match decision {
        Decision::Approve(_) => current == "pending" || current == "rejected",
        Decision::Reject => current == "pending",
        Decision::Suspend => current == "active",
        Decision::Reactivate => current == "suspended",
    };
    if !allowed {
        return Err(ApiError::invalid(
            "status",
            &format!("transition from {current} is not allowed"),
        ));
    }
    let mut detail = json!({ "reason": reason });
    if let Decision::Approve(grade) = decision {
        let outcome = super::membership_card::approve(conn, actor, id, card_required, at).await?;
        detail["membership_card"] = json!(outcome);
        detail["role"] = json!(grade.as_str());
        sqlx::query("UPDATE users SET role = ? WHERE id = ?")
            .bind(grade.as_str())
            .bind(id)
            .execute(&mut *conn)
            .await?;
        if !grade.can_hold_sectors() {
            sqlx::query("DELETE FROM sector_coordinators WHERE user_id = ?")
                .bind(id)
                .execute(&mut *conn)
                .await?;
        }
    }
    let (status, kept_reason, account_kind, admin_action) = match decision {
        Decision::Approve(_) => ("active", None, "approved", "user_approved"),
        Decision::Reject => ("rejected", reason, "rejected", "user_rejected"),
        Decision::Suspend => ("suspended", reason, "suspended", "user_suspended"),
        Decision::Reactivate => ("active", None, "reactivated", "user_reactivated"),
    };
    sqlx::query(
        "UPDATE users SET status = ?, status_reason = ?, status_changed_at = ?, status_changed_by = ?, registration_note = NULL, updated_at = ? WHERE id = ?",
    )
    .bind(status)
    .bind(kept_reason)
    .bind(at)
    .bind(&actor.id)
    .bind(at)
    .bind(id)
    .execute(&mut *conn)
    .await?;
    if decision == Decision::Suspend {
        accounts::revoke_all_families(&mut *conn, id, at).await?;
    }
    match moderated {
        Some(m) => {
            accounts::moderation_event(
                &mut *conn,
                id,
                account_kind,
                &actor.id,
                at,
                m.reason,
                m.target,
            )
            .await?
        }
        None => match decision {
            Decision::Approve(grade) => {
                accounts::grade_event(&mut *conn, id, account_kind, &actor.id, at, grade.as_str())
                    .await?
            }
            _ => event(&mut *conn, id, account_kind, Some(&actor.id), at).await?,
        },
    }
    admin_event(
        &mut *conn,
        (&actor.id, &actor.pseudonym),
        admin_action,
        ("user", id),
        &detail,
        at,
    )
    .await?;
    Ok(())
}

async fn decide(
    state: &AppState,
    actor: &Actor,
    id: &str,
    decision: Decision,
    reason: Option<&str>,
) -> ApiResult<()> {
    not_on_oneself(actor, id)?;
    let reason = clean_reason(reason)?;
    if decision == Decision::Reject && reason.is_none() {
        return Err(reason_required());
    }
    let mut tx = state.pool.begin_with("BEGIN IMMEDIATE").await?;
    let at = state.clock.stamp();
    apply_decision(
        &mut tx,
        actor,
        id,
        decision,
        reason.as_deref(),
        &at,
        None,
        state.config.registration_requires_membership_card,
    )
    .await?;
    tx.commit().await?;
    Ok(())
}

fn grade_of(body: &Value) -> ApiResult<Option<Role>> {
    match body.get("role") {
        None | Some(Value::Null) => Ok(None),
        Some(v) => v
            .as_str()
            .and_then(Role::from_code)
            .map(Some)
            .ok_or_else(|| {
                ApiError::invalid(
                    "role",
                    "must be observer, confirmed_observer, data_manager or admin",
                )
            }),
    }
}

pub async fn set_status(
    State(state): State<AppState>,
    AuthUser(actor): AuthUser,
    Path(id): Path<String>,
    ApiJson(body): ApiJson<Value>,
) -> ApiResult<Json<Value>> {
    actor.require_admin_session()?;
    let reason = match body.get("reason") {
        None | Some(Value::Null) => None,
        Some(Value::String(s)) => Some(s.as_str()),
        Some(_) => return Err(ApiError::invalid("reason", "must be a string")),
    };
    let target: Option<String> = sqlx::query_scalar("SELECT status FROM users WHERE id = ?")
        .bind(&id)
        .fetch_optional(&state.pool)
        .await?;
    let target = target.ok_or_else(ApiError::not_found)?;
    let grade = grade_of(&body)?;
    let decision = match body.get("status").and_then(Value::as_str) {
        Some("active") if target == "suspended" && grade.is_none() => Decision::Reactivate,
        Some("active") if target != "suspended" => {
            Decision::Approve(grade.unwrap_or(Role::Observer))
        }
        Some(_) if grade.is_some() => {
            return Err(ApiError::invalid(
                "role",
                "only allowed when approving a pending or rejected account",
            ));
        }
        Some("rejected") => Decision::Reject,
        Some("suspended") => Decision::Suspend,
        _ => {
            return Err(ApiError::invalid(
                "status",
                "must be active, rejected or suspended",
            ));
        }
    };
    decide(&state, &actor, &id, decision, reason).await?;
    let mut conn = state.pool.acquire().await?;
    load_user(&mut conn, &id)
        .await?
        .map(Json)
        .ok_or_else(ApiError::not_found)
}

#[derive(serde::Deserialize)]
pub struct StaffReq {
    staff: bool,
}

pub async fn set_staff(
    State(state): State<AppState>,
    AuthUser(actor): AuthUser,
    Path(id): Path<String>,
    ApiJson(req): ApiJson<StaffReq>,
) -> ApiResult<Json<Value>> {
    actor.require_admin_session()?;
    let mut tx = state.pool.begin_with("BEGIN IMMEDIATE").await?;
    let at = state.clock.stamp();
    let done = sqlx::query("UPDATE users SET staff = ?, updated_at = ? WHERE id = ?")
        .bind(req.staff)
        .bind(&at)
        .bind(&id)
        .execute(&mut *tx)
        .await?;
    if done.rows_affected() == 0 {
        return Err(ApiError::not_found());
    }
    admin_event(
        &mut tx,
        (&actor.id, &actor.pseudonym),
        "user_staff_changed",
        ("user", &id),
        &json!({ "staff": req.staff }),
        &at,
    )
    .await?;
    let user = load_user(&mut tx, &id)
        .await?
        .ok_or_else(ApiError::not_found)?;
    tx.commit().await?;
    Ok(Json(user))
}

pub async fn reset_code(
    State(state): State<AppState>,
    AuthUser(actor): AuthUser,
    Path(id): Path<String>,
) -> ApiResult<(StatusCode, Json<Value>)> {
    actor.require_admin_session()?;
    not_on_oneself(&actor, &id)?;
    let mut tx = state.pool.begin_with("BEGIN IMMEDIATE").await?;
    let exists: i64 = sqlx::query_scalar("SELECT COUNT(*) FROM users WHERE id = ?")
        .bind(&id)
        .fetch_one(&mut *tx)
        .await?;
    if exists == 0 {
        return Err(ApiError::not_found());
    }
    let (code, expires_at) =
        issue_reset_code(&state, &mut tx, &id, (&actor.id, &actor.pseudonym)).await?;
    tx.commit().await?;
    Ok((
        StatusCode::CREATED,
        Json(json!({ "code": code, "expires_at": expires_at })),
    ))
}

pub async fn reset_2fa(
    State(state): State<AppState>,
    AuthUser(actor): AuthUser,
    Path(id): Path<String>,
) -> ApiResult<StatusCode> {
    actor.require_admin_session()?;
    not_on_oneself(&actor, &id)?;
    let mut tx = state.pool.begin_with("BEGIN IMMEDIATE").await?;
    let exists: i64 = sqlx::query_scalar("SELECT COUNT(*) FROM users WHERE id = ?")
        .bind(&id)
        .fetch_one(&mut *tx)
        .await?;
    if exists == 0 {
        return Err(ApiError::not_found());
    }
    reset_totp(&state, &mut tx, &id, (&actor.id, &actor.pseudonym)).await?;
    tx.commit().await?;
    Ok(StatusCode::NO_CONTENT)
}

async fn erase_account(state: &AppState, actor: &Actor, id: &str, mode: &str) -> ApiResult<()> {
    not_on_oneself(actor, id)?;
    let mut tx = state.pool.begin_with("BEGIN IMMEDIATE").await?;
    let exists: i64 = sqlx::query_scalar("SELECT COUNT(*) FROM users WHERE id = ?")
        .bind(id)
        .fetch_one(&mut *tx)
        .await?;
    if exists == 0 {
        return Err(ApiError::not_found());
    }
    admin_event(
        &mut tx,
        (&actor.id, &actor.pseudonym),
        "user_deleted",
        ("user", id),
        &json!({ "mode": mode }),
        &state.clock.stamp(),
    )
    .await?;
    tx.commit().await?;
    accounts::erase_user(&state.pool, state.photos.as_ref(), id, mode).await?;
    Ok(())
}

pub async fn delete(
    State(state): State<AppState>,
    AuthUser(actor): AuthUser,
    Path(id): Path<String>,
    Query(p): Query<Params>,
) -> ApiResult<StatusCode> {
    actor.require_admin_session()?;
    let mode = match p.get("mode").map(String::as_str) {
        Some(m @ ("anonymise" | "delete")) => m.to_string(),
        _ => return Err(ApiError::invalid("mode", "must be anonymise or delete")),
    };
    erase_account(&state, &actor, &id, &mode).await?;
    Ok(StatusCode::NO_CONTENT)
}

pub async fn bulk(
    State(state): State<AppState>,
    AuthUser(actor): AuthUser,
    ApiJson(body): ApiJson<Value>,
) -> ApiResult<Json<Value>> {
    actor.require_admin_session()?;
    let action = body
        .get("action")
        .and_then(Value::as_str)
        .unwrap_or_default();
    if ![
        "approve",
        "reject",
        "suspend",
        "reactivate",
        "delete_anonymise",
        "delete",
    ]
    .contains(&action)
    {
        return Err(ApiError::invalid("action", "unknown action"));
    }
    let ids: Vec<String> = match body.get("user_ids") {
        Some(Value::Array(a)) => a
            .iter()
            .map(|v| v.as_str().map(str::to_string))
            .collect::<Option<Vec<_>>>()
            .ok_or_else(|| ApiError::invalid("user_ids", "must be strings"))?,
        _ => return Err(ApiError::invalid("user_ids", "must be an array")),
    };
    if ids.len() > BULK_MAX {
        return Err(ApiError::too_large());
    }
    if ids.is_empty() {
        return Err(ApiError::invalid("user_ids", "at least one id"));
    }
    let reason = match body.get("reason") {
        None | Some(Value::Null) => None,
        Some(Value::String(s)) => Some(s.as_str()),
        Some(_) => return Err(ApiError::invalid("reason", "must be a string")),
    };
    if clean_reason(reason)?.is_none() && action == "reject" {
        return Err(reason_required());
    }
    let grade = grade_of(&body)?;
    if grade.is_some() && action != "approve" {
        return Err(ApiError::invalid("role", "only allowed with approve"));
    }
    let mut seen = std::collections::HashSet::new();
    let mut results = Vec::new();
    for id in ids.into_iter().filter(|i| seen.insert(i.clone())) {
        let done = match action {
            "approve" => {
                let grade = grade.unwrap_or(Role::Observer);
                decide(&state, &actor, &id, Decision::Approve(grade), None).await
            }
            "reject" => decide(&state, &actor, &id, Decision::Reject, reason).await,
            "suspend" => decide(&state, &actor, &id, Decision::Suspend, reason).await,
            "reactivate" => decide(&state, &actor, &id, Decision::Reactivate, None).await,
            "delete_anonymise" => erase_account(&state, &actor, &id, "anonymise").await,
            _ => erase_account(&state, &actor, &id, "delete").await,
        };
        results.push(match done {
            Ok(()) => json!({ "user_id": id, "ok": true }),
            Err(e) if e.status.is_server_error() => return Err(e),
            Err(e) => json!({ "user_id": id, "ok": false, "error": e.problem() }),
        });
    }
    Ok(Json(json!({ "results": results })))
}
