use super::util::*;
use crate::app::AppState;
use crate::auth::extract::{ApiJson, AuthUser};
use crate::config::ApnsEnv;
use crate::domain::actor::Role;
use crate::domain::spec::valid_id;
use crate::domain::time;
use crate::error::{ApiError, ApiResult, FieldError};
use crate::push::{Delivery, KINDS, MESSAGES_ENABLED};
use axum::Json;
use axum::extract::{Path, Query, State};
use axum::http::StatusCode;
use axum::response::{IntoResponse, Response};
use chrono::Duration;
use serde::Deserialize;
use serde_json::{Map, Value, json};
use sqlx::{QueryBuilder, Row, Sqlite};

const TITLE_MAX: usize = 60;
const BODY_MAX: usize = 300;
const RETENTION_DAYS: i64 = 90;
const DUPLICATE_WINDOW: Duration = Duration::hours(24);
const BURST_WINDOW: Duration = Duration::seconds(60);

async fn preferences_json(
    state: &AppState,
    account: &str,
    admin: bool,
) -> Result<Value, sqlx::Error> {
    let rows =
        sqlx::query("SELECT kind, enabled FROM notification_preferences WHERE account_id = ?")
            .bind(account)
            .fetch_all(&state.pool)
            .await?;
    let stored = |kind: &str| {
        rows.iter()
            .find(|r| r.get::<String, _>("kind") == kind)
            .is_none_or(|r| r.get::<i64, _>("enabled") == 1)
    };
    let mut out = Map::new();
    if admin {
        out.insert("registrations".into(), json!(stored("registrations")));
    }
    out.insert("messages".into(), json!(stored("messages")));
    Ok(Value::Object(out))
}

pub async fn get_preferences(
    State(state): State<AppState>,
    AuthUser(actor): AuthUser,
) -> ApiResult<Json<Value>> {
    Ok(Json(
        preferences_json(&state, &actor.id, actor.is_admin()).await?,
    ))
}

pub async fn patch_preferences(
    State(state): State<AppState>,
    AuthUser(actor): AuthUser,
    ApiJson(body): ApiJson<Value>,
) -> ApiResult<Json<Value>> {
    let Some(map) = body.as_object().filter(|m| !m.is_empty()) else {
        return Err(ApiError::invalid(
            "body",
            "expected at least one preference",
        ));
    };
    let mut errors = Vec::new();
    let mut changes = Vec::new();
    for (key, value) in map {
        if !KINDS.contains(&key.as_str()) || (key == "registrations" && !actor.is_admin()) {
            errors.push(FieldError::new(key, "unknown notification kind"));
        } else if let Some(enabled) = value.as_bool() {
            changes.push((key.clone(), enabled));
        } else {
            errors.push(FieldError::new(key, "must be a boolean"));
        }
    }
    if !errors.is_empty() {
        return Err(ApiError::validation(errors));
    }
    let at = state.clock.stamp();
    let mut tx = state.pool.begin_with("BEGIN IMMEDIATE").await?;
    for (kind, enabled) in changes {
        sqlx::query(
            "INSERT INTO notification_preferences (account_id, kind, enabled, updated_at) VALUES (?, ?, ?, ?)
             ON CONFLICT (account_id, kind) DO UPDATE SET enabled = excluded.enabled, updated_at = excluded.updated_at",
        )
        .bind(&actor.id)
        .bind(&kind)
        .bind(i64::from(enabled))
        .bind(&at)
        .execute(&mut *tx)
        .await?;
    }
    tx.commit().await?;
    Ok(Json(
        preferences_json(&state, &actor.id, actor.is_admin()).await?,
    ))
}

fn member_json(r: &sqlx::sqlite::SqliteRow) -> Value {
    json!({
        "id": r.get::<String, _>("id"),
        "title": r.get::<String, _>("title"),
        "body": r.get::<String, _>("body"),
        "created_at": r.get::<String, _>("created_at"),
    })
}

const MEMBER_SELECT: &str = "SELECT n.id, n.title, n.body, n.created_at FROM admin_notifications n
    JOIN admin_notification_recipients r ON r.notification_id = n.id
    WHERE r.account_id = ? AND n.created_at >= ?";

pub async fn list_mine(
    State(state): State<AppState>,
    AuthUser(actor): AuthUser,
    Query(p): Query<Params>,
) -> ApiResult<Json<Value>> {
    let lim = limit(&p, 50, 100)?;
    let since = time::fmt(state.clock.now() - Duration::days(RETENTION_DAYS));
    let rows = sqlx::query(sqlx::AssertSqlSafe(format!(
        "{MEMBER_SELECT} ORDER BY n.created_at DESC, n.id DESC LIMIT ?"
    )))
    .bind(&actor.id)
    .bind(since)
    .bind(lim)
    .fetch_all(&state.pool)
    .await?;
    Ok(Json(
        json!({ "items": rows.iter().map(member_json).collect::<Vec<_>>() }),
    ))
}

pub async fn get_mine(
    State(state): State<AppState>,
    AuthUser(actor): AuthUser,
    Path(id): Path<String>,
) -> ApiResult<Json<Value>> {
    let since = time::fmt(state.clock.now() - Duration::days(RETENTION_DAYS));
    let row = sqlx::query(sqlx::AssertSqlSafe(format!("{MEMBER_SELECT} AND n.id = ?")))
        .bind(&actor.id)
        .bind(since)
        .bind(&id)
        .fetch_optional(&state.pool)
        .await?
        .ok_or_else(ApiError::not_found)?;
    Ok(Json(member_json(&row)))
}

const ADMIN_SELECT: &str = "SELECT n.*, u.pseudonym AS author_pseudonym FROM admin_notifications n
    LEFT JOIN users u ON u.id = n.author_id";

fn admin_json(r: &sqlx::sqlite::SqliteRow) -> Value {
    let grades: Value =
        serde_json::from_str(&r.get::<String, _>("grades")).unwrap_or_else(|_| json!([]));
    json!({
        "id": r.get::<String, _>("id"),
        "title": r.get::<String, _>("title"),
        "body": r.get::<String, _>("body"),
        "audience": r.get::<String, _>("audience"),
        "grades": grades,
        "author_id": r.get::<Option<String>, _>("author_id"),
        "author_pseudonym": r.get::<Option<String>, _>("author_pseudonym"),
        "created_at": r.get::<String, _>("created_at"),
        "status": r.get::<String, _>("status"),
        "targeted_accounts": r.get::<i64, _>("targeted_accounts"),
        "devices_targeted": r.get::<i64, _>("devices_targeted"),
        "devices_delivered": r.get::<i64, _>("devices_delivered"),
        "devices_failed": r.get::<i64, _>("devices_failed"),
        "completed_at": r.get::<Option<String>, _>("completed_at"),
    })
}

pub async fn admin_list(
    State(state): State<AppState>,
    AuthUser(actor): AuthUser,
    Query(p): Query<Params>,
) -> ApiResult<Json<Value>> {
    actor.require_admin_session()?;
    let lim = limit(&p, 50, 200)?;
    let cursor = pair_cursor(&p)?;
    let mut qb = QueryBuilder::<Sqlite>::new(ADMIN_SELECT);
    qb.push(" WHERE 1 = 1");
    if let Some((at, id)) = &cursor {
        qb.push(" AND (n.created_at, n.id) < (")
            .push_bind(at.clone())
            .push(", ")
            .push_bind(id.clone())
            .push(")");
    }
    qb.push(" ORDER BY n.created_at DESC, n.id DESC LIMIT ")
        .push_bind(lim + 1);
    let rows = qb.build().fetch_all(&state.pool).await?;
    let more = rows.len() as i64 > lim;
    let kept: Vec<_> = rows.iter().take(lim as usize).collect();
    let next = kept
        .last()
        .filter(|_| more)
        .map(|r| (r.get::<String, _>("created_at"), r.get::<String, _>("id")));
    Ok(Json(page(kept.into_iter().map(admin_json).collect(), next)))
}

struct Audience {
    audience: &'static str,
    roles: Vec<Role>,
}

impl Audience {
    fn grades(&self) -> Vec<&'static str> {
        if self.audience == "all" {
            Vec::new()
        } else {
            self.roles.iter().map(Role::as_str).collect()
        }
    }

    fn filter(&self, qb: &mut QueryBuilder<Sqlite>) {
        qb.push(" AND u.role IN (");
        let mut sep = qb.separated(", ");
        for role in &self.roles {
            sep.push_bind(role.as_str());
        }
        qb.push(")");
    }
}

fn parse_audience(
    audience: &str,
    grades: &Option<Vec<String>>,
    errors: &mut Vec<FieldError>,
) -> Option<Audience> {
    let listed = grades.as_deref().unwrap_or_default();
    match audience {
        "all" => {
            if !listed.is_empty() {
                errors.push(FieldError::new(
                    "grades",
                    "must be empty for the audience all",
                ));
                return None;
            }
            Some(Audience {
                audience: "all",
                roles: Role::ALL.to_vec(),
            })
        }
        "grades" => {
            let mut roles = Vec::new();
            for g in listed {
                match Role::from_code(g) {
                    Some(r) if !roles.contains(&r) => roles.push(r),
                    _ => {
                        errors.push(FieldError::new("grades", "unknown or repeated grade"));
                        return None;
                    }
                }
            }
            if roles.is_empty() || roles.len() > 4 {
                errors.push(FieldError::new("grades", "1 to 4 grades"));
                return None;
            }
            roles.sort();
            Some(Audience {
                audience: "grades",
                roles,
            })
        }
        _ => {
            errors.push(FieldError::new("audience", "all or grades"));
            None
        }
    }
}

const ACTIVE_ACCOUNT: &str = "u.status = 'active' AND u.deletion_due_at IS NULL";

#[derive(Deserialize)]
pub struct PreviewReq {
    audience: String,
    grades: Option<Vec<String>>,
}

pub async fn admin_preview(
    State(state): State<AppState>,
    AuthUser(actor): AuthUser,
    ApiJson(req): ApiJson<PreviewReq>,
) -> ApiResult<Json<Value>> {
    actor.require_admin_session()?;
    let mut errors = Vec::new();
    let audience = parse_audience(&req.audience, &req.grades, &mut errors);
    let Some(audience) = audience.filter(|_| errors.is_empty()) else {
        return Err(ApiError::validation(errors));
    };
    let mut qb = QueryBuilder::<Sqlite>::new(format!(
        "SELECT COUNT(*) FROM users u WHERE {ACTIVE_ACCOUNT}"
    ));
    audience.filter(&mut qb);
    let accounts: i64 = qb.build_query_scalar().fetch_one(&state.pool).await?;
    let mut qb = QueryBuilder::<Sqlite>::new(format!(
        "SELECT COUNT(*) FROM push_devices d JOIN users u ON u.id = d.account_id WHERE {ACTIVE_ACCOUNT} AND {MESSAGES_ENABLED}"
    ));
    audience.filter(&mut qb);
    let devices: i64 = qb.build_query_scalar().fetch_one(&state.pool).await?;
    Ok(Json(
        json!({ "targeted_accounts": accounts, "devices_targeted": devices }),
    ))
}

#[derive(Deserialize)]
pub struct SendReq {
    id: String,
    title: String,
    body: String,
    audience: String,
    grades: Option<Vec<String>>,
}

pub async fn admin_send(
    State(state): State<AppState>,
    AuthUser(actor): AuthUser,
    ApiJson(req): ApiJson<SendReq>,
) -> ApiResult<Response> {
    actor.require_admin_session()?;
    let now = state.clock.now();
    let mut tx = state.pool.begin_with("BEGIN IMMEDIATE").await?;
    let existing = sqlx::query(sqlx::AssertSqlSafe(format!(
        "{ADMIN_SELECT} WHERE n.id = ?"
    )))
    .bind(&req.id)
    .fetch_optional(&mut *tx)
    .await?;
    if let Some(row) = existing {
        return Ok(Json(admin_json(&row)).into_response());
    }

    let mut errors = Vec::new();
    if !valid_id(&req.id) {
        errors.push(FieldError::new("id", "must be a lowercase UUID"));
    }
    let title = req.title.trim().to_string();
    let body = req.body.trim().to_string();
    let title_len = title.chars().count();
    if !(1..=TITLE_MAX).contains(&title_len) || title.chars().any(char::is_control) {
        errors.push(FieldError::new(
            "title",
            "1 to 60 characters, no control character",
        ));
    }
    let body_len = body.chars().count();
    if !(1..=BODY_MAX).contains(&body_len) || body.chars().any(|c| c.is_control() && c != '\n') {
        errors.push(FieldError::new(
            "body",
            "1 to 300 characters, no control character except line feed",
        ));
    }
    let audience = parse_audience(&req.audience, &req.grades, &mut errors);
    let Some(audience) = audience.filter(|_| errors.is_empty()) else {
        return Err(ApiError::validation(errors));
    };
    let grades = serde_json::to_string(&audience.grades()).unwrap_or_else(|_| "[]".into());

    let duplicate: i64 = sqlx::query_scalar(
        "SELECT COUNT(*) FROM admin_notifications
         WHERE title = ? AND body = ? AND audience = ? AND grades = ? AND status <> 'interrupted' AND created_at >= ?",
    )
    .bind(&title)
    .bind(&body)
    .bind(audience.audience)
    .bind(&grades)
    .bind(time::fmt(now - DUPLICATE_WINDOW))
    .fetch_one(&mut *tx)
    .await?;
    if duplicate > 0 {
        return Err(ApiError::conflict("notification_duplicate"));
    }
    let previous: Option<String> =
        sqlx::query_scalar("SELECT MAX(created_at) FROM admin_notifications WHERE author_id = ?")
            .bind(&actor.id)
            .fetch_one(&mut *tx)
            .await?;
    if let Some(at) = previous.as_deref().and_then(time::parse)
        && now - at < BURST_WINDOW
    {
        let wait = (at + BURST_WINDOW - now).num_milliseconds().max(0) as u64;
        return Err(ApiError::rate_limited(wait.div_ceil(1000).max(1)));
    }

    let created_at = state.clock.stamp();
    sqlx::query(
        "INSERT INTO admin_notifications (id, author_id, title, body, audience, grades, created_at) VALUES (?, ?, ?, ?, ?, ?, ?)",
    )
    .bind(&req.id)
    .bind(&actor.id)
    .bind(&title)
    .bind(&body)
    .bind(audience.audience)
    .bind(&grades)
    .bind(&created_at)
    .execute(&mut *tx)
    .await?;
    let mut qb = QueryBuilder::<Sqlite>::new(
        "INSERT INTO admin_notification_recipients (notification_id, account_id) SELECT ",
    );
    qb.push_bind(req.id.clone())
        .push(format!(", u.id FROM users u WHERE {ACTIVE_ACCOUNT}"));
    audience.filter(&mut qb);
    let targeted = qb.build().execute(&mut *tx).await?.rows_affected();
    sqlx::query("UPDATE admin_notifications SET targeted_accounts = ? WHERE id = ?")
        .bind(targeted as i64)
        .bind(&req.id)
        .execute(&mut *tx)
        .await?;
    let row = sqlx::query(sqlx::AssertSqlSafe(format!(
        "{ADMIN_SELECT} WHERE n.id = ?"
    )))
    .bind(&req.id)
    .fetch_one(&mut *tx)
    .await?;
    tx.commit().await?;
    state
        .push
        .spawn_admin_message(state.pool.clone(), req.id.clone(), now);
    Ok((StatusCode::ACCEPTED, Json(admin_json(&row))).into_response())
}

fn delivery_json(d: &Option<Delivery>) -> Value {
    match d {
        None => Value::Null,
        Some(d) => json!({
            "at": time::fmt(d.at),
            "kind": d.kind,
            "outcome": d.outcome.as_str(),
            "http_status": d.http_status,
            "reason": d.reason,
        }),
    }
}

pub async fn push_status(
    State(state): State<AppState>,
    AuthUser(actor): AuthUser,
) -> ApiResult<Json<Value>> {
    actor.require_admin_session()?;
    let accounts: i64 = sqlx::query_scalar("SELECT COUNT(DISTINCT account_id) FROM push_devices")
        .fetch_one(&state.pool)
        .await?;
    let service = async |platform: &'static str| -> Result<Value, sqlx::Error> {
        let devices: i64 =
            sqlx::query_scalar("SELECT COUNT(*) FROM push_devices WHERE platform = ?")
                .bind(platform)
                .fetch_one(&state.pool)
                .await?;
        let status = state.push.service_status(platform);
        Ok(json!({
            "configured": status.configured,
            "disabled_reason": status.disabled_reason,
            "devices": devices,
            "last": delivery_json(&status.log.last),
            "last_failure": delivery_json(&status.log.last_failure),
        }))
    };
    let mut apns = service("apns").await?;
    apns["environment"] = json!(match state.config.apns_env {
        ApnsEnv::Production => "production",
        ApnsEnv::Sandbox => "sandbox",
    });
    apns["topic"] = json!(state.config.apns_topic);
    let mut fcm = service("fcm").await?;
    fcm["project_id"] = json!(state.push.project_id());
    Ok(Json(json!({
        "since": time::fmt(state.started_at),
        "accounts_with_devices": accounts,
        "apns": apns,
        "fcm": fcm,
    })))
}
