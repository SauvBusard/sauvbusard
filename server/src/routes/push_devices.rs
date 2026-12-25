use crate::app::AppState;
use crate::auth::extract::{ApiJson, AuthUser};
use crate::error::{ApiError, ApiResult, FieldError};
use crate::push::{self, MAX_DEVICES};
use axum::Json;
use axum::extract::{Path, State};
use axum::http::StatusCode;
use axum::response::{IntoResponse, Response};
use serde::Deserialize;
use serde_json::{Value, json};
use sqlx::{Row, SqliteConnection};

const MAX_APP_VERSION: usize = 32;

async fn device_event(
    conn: &mut SqliteConnection,
    user_id: &str,
    kind: &str,
    device_id: &str,
    at: &str,
) -> Result<(), sqlx::Error> {
    sqlx::query(
        "INSERT INTO account_events (id, user_id, kind, at, target_type, target_id) VALUES (?, ?, ?, ?, 'push_device', ?)",
    )
    .bind(uuid::Uuid::now_v7().to_string())
    .bind(user_id)
    .bind(kind)
    .bind(at)
    .bind(device_id)
    .execute(conn)
    .await?;
    Ok(())
}

fn device_json(id: &str, platform: &str, created_at: &str, last_used_at: &str) -> Value {
    json!({
        "id": id,
        "platform": platform,
        "created_at": created_at,
        "last_used_at": last_used_at,
    })
}

pub async fn list(
    State(state): State<AppState>,
    AuthUser(actor): AuthUser,
) -> ApiResult<Json<Value>> {
    let rows = sqlx::query(
        "SELECT id, platform, created_at, last_used_at FROM push_devices WHERE account_id = ? ORDER BY created_at DESC, id DESC",
    )
    .bind(&actor.id)
    .fetch_all(&state.pool)
    .await?;
    Ok(Json(Value::Array(
        rows.iter()
            .map(|r| {
                device_json(
                    &r.get::<String, _>("id"),
                    &r.get::<String, _>("platform"),
                    &r.get::<String, _>("created_at"),
                    &r.get::<String, _>("last_used_at"),
                )
            })
            .collect(),
    )))
}

#[derive(Deserialize)]
pub struct RegisterReq {
    platform: String,
    token: String,
    app_version: Option<String>,
}

pub async fn register(
    State(state): State<AppState>,
    AuthUser(actor): AuthUser,
    ApiJson(req): ApiJson<RegisterReq>,
) -> ApiResult<Response> {
    let token = req.token.trim().to_string();
    let mut errors = Vec::new();
    match req.platform.as_str() {
        "apns" => {
            if !push::valid_apns_token(&token) {
                errors.push(FieldError::new("token", "64 to 200 hexadecimal characters"));
            }
        }
        "fcm" => {
            if !push::valid_fcm_token(&token) {
                errors.push(FieldError::new(
                    "token",
                    "100 to 4096 characters among letters, digits, _ : -",
                ));
            }
        }
        _ => errors.push(FieldError::new("platform", "apns or fcm")),
    }
    let app_version = req
        .app_version
        .map(|v| v.trim().to_string())
        .filter(|v| !v.is_empty());
    if app_version
        .as_ref()
        .is_some_and(|v| v.chars().count() > MAX_APP_VERSION || v.chars().any(char::is_control))
    {
        errors.push(FieldError::new("app_version", "at most 32 characters"));
    }
    if !errors.is_empty() {
        return Err(ApiError::validation(errors));
    }
    let token = if req.platform == "apns" {
        token.to_ascii_lowercase()
    } else {
        token
    };
    let at = state.clock.stamp();
    let mut tx = state.pool.begin_with("BEGIN IMMEDIATE").await?;
    let existing = sqlx::query(
        "SELECT id, account_id, created_at FROM push_devices WHERE platform = ? AND token = ?",
    )
    .bind(&req.platform)
    .bind(&token)
    .fetch_optional(&mut *tx)
    .await?;
    if let Some(row) = &existing
        && row.get::<String, _>("account_id") == actor.id
    {
        let id: String = row.get("id");
        sqlx::query("UPDATE push_devices SET app_version = ?, last_used_at = ? WHERE id = ?")
            .bind(&app_version)
            .bind(&at)
            .bind(&id)
            .execute(&mut *tx)
            .await?;
        tx.commit().await?;
        let created_at: String = row.get("created_at");
        return Ok(Json(device_json(&id, &req.platform, &created_at, &at)).into_response());
    }
    let owned: i64 = sqlx::query_scalar("SELECT COUNT(*) FROM push_devices WHERE account_id = ?")
        .bind(&actor.id)
        .fetch_one(&mut *tx)
        .await?;
    if owned >= MAX_DEVICES {
        return Err(ApiError::conflict("device_limit_reached"));
    }
    if let Some(row) = existing {
        let old_id: String = row.get("id");
        let old_owner: String = row.get("account_id");
        sqlx::query("DELETE FROM push_devices WHERE id = ?")
            .bind(&old_id)
            .execute(&mut *tx)
            .await?;
        device_event(&mut tx, &old_owner, "push_device_removed", &old_id, &at).await?;
    }
    let id = uuid::Uuid::now_v7().to_string();
    sqlx::query(
        "INSERT INTO push_devices (id, account_id, platform, token, app_version, created_at, last_used_at) VALUES (?, ?, ?, ?, ?, ?, ?)",
    )
    .bind(&id)
    .bind(&actor.id)
    .bind(&req.platform)
    .bind(&token)
    .bind(&app_version)
    .bind(&at)
    .bind(&at)
    .execute(&mut *tx)
    .await?;
    device_event(&mut tx, &actor.id, "push_device_registered", &id, &at).await?;
    tx.commit().await?;
    Ok((
        StatusCode::CREATED,
        Json(device_json(&id, &req.platform, &at, &at)),
    )
        .into_response())
}

pub async fn remove(
    State(state): State<AppState>,
    AuthUser(actor): AuthUser,
    Path(id): Path<String>,
) -> ApiResult<StatusCode> {
    let at = state.clock.stamp();
    let mut tx = state.pool.begin_with("BEGIN IMMEDIATE").await?;
    let done = sqlx::query("DELETE FROM push_devices WHERE id = ? AND account_id = ?")
        .bind(&id)
        .bind(&actor.id)
        .execute(&mut *tx)
        .await?
        .rows_affected();
    if done == 0 {
        return Err(ApiError::not_found());
    }
    device_event(&mut tx, &actor.id, "push_device_removed", &id, &at).await?;
    tx.commit().await?;
    Ok(StatusCode::NO_CONTENT)
}

pub async fn test(
    State(state): State<AppState>,
    AuthUser(actor): AuthUser,
) -> ApiResult<Json<Value>> {
    let owned: i64 = sqlx::query_scalar("SELECT COUNT(*) FROM push_devices WHERE account_id = ?")
        .bind(&actor.id)
        .fetch_one(&state.pool)
        .await?;
    if owned == 0 {
        return Err(ApiError::conflict("no_push_device"));
    }
    let now = state.clock.now();
    state
        .push
        .claim_test(&actor.id, now)
        .map_err(ApiError::rate_limited)?;
    let results = state.push.send_test(&state.pool, &actor.id, now).await?;
    Ok(Json(json!({
        "results": results
            .iter()
            .map(|r| json!({
                "device_id": r.device_id,
                "platform": r.platform,
                "outcome": r.outcome,
                "reason": r.reason,
            }))
            .collect::<Vec<_>>(),
    })))
}
