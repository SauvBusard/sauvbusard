use crate::app::AppState;
use crate::auth::accounts::confirm_identity;
use crate::auth::extract::{ApiJson, AuthUser, MeUser};
use crate::auth::pat;
use crate::domain::actor::Role;
use crate::domain::time;
use crate::error::{ApiError, ApiResult, FieldError};
use axum::Json;
use axum::extract::{Path, State};
use axum::http::StatusCode;
use axum::response::{IntoResponse, Response};
use serde::Deserialize;
use serde_json::{Value, json};
use sqlx::{Row, SqliteConnection};

const DEFAULT_DAYS: i64 = 90;
const MAX_DAYS: i64 = 365;
const MAX_NAME: usize = 60;

fn scopes(can_write: bool) -> Value {
    if can_write {
        json!(["read", "write"])
    } else {
        json!(["read"])
    }
}

async fn token_event(
    conn: &mut SqliteConnection,
    user_id: &str,
    kind: &str,
    token_id: &str,
    at: &str,
) -> Result<(), sqlx::Error> {
    sqlx::query(
        "INSERT INTO account_events (id, user_id, kind, at, target_type, target_id) VALUES (?, ?, ?, ?, 'personal_token', ?)",
    )
    .bind(uuid::Uuid::now_v7().to_string())
    .bind(user_id)
    .bind(kind)
    .bind(at)
    .bind(token_id)
    .execute(conn)
    .await?;
    Ok(())
}

pub async fn list(State(state): State<AppState>, MeUser(actor): MeUser) -> ApiResult<Json<Value>> {
    let rows = sqlx::query(
        "SELECT id, name, created_at, expires_at, last_used_at, can_write FROM personal_tokens
         WHERE account_id = ? AND revoked_at IS NULL AND expires_at > ? ORDER BY created_at DESC, id DESC",
    )
    .bind(&actor.id)
    .bind(time::fmt(state.clock.now()))
    .fetch_all(&state.pool)
    .await?;
    Ok(Json(Value::Array(
        rows.iter()
            .map(|r| {
                json!({
                    "id": r.get::<String, _>("id"),
                    "name": r.get::<String, _>("name"),
                    "created_at": r.get::<String, _>("created_at"),
                    "expires_at": r.get::<String, _>("expires_at"),
                    "last_used_at": r.get::<Option<String>, _>("last_used_at"),
                    "scopes": scopes(r.get::<i64, _>("can_write") == 1),
                })
            })
            .collect(),
    )))
}

#[derive(Deserialize)]
pub struct CreateReq {
    name: String,
    expires_in_days: Option<i64>,
    password: String,
    code: Option<String>,
    scopes: Option<Vec<String>>,
}

pub async fn create(
    State(state): State<AppState>,
    AuthUser(actor): AuthUser,
    ApiJson(req): ApiJson<CreateReq>,
) -> ApiResult<Response> {
    actor.require_grade(Role::DataManager)?;
    super::security::throttle(&state, &actor.id)?;
    let name = req.name.trim().to_string();
    let days = req.expires_in_days.unwrap_or(DEFAULT_DAYS);
    let mut errors = Vec::new();
    if name.is_empty() || name.chars().count() > MAX_NAME || name.chars().any(char::is_control) {
        errors.push(FieldError::new("name", "1 to 60 characters"));
    }
    if !(1..=MAX_DAYS).contains(&days) {
        errors.push(FieldError::new("expires_in_days", "1 to 365"));
    }
    let requested = req.scopes.unwrap_or_else(|| vec!["read".to_string()]);
    if !requested.iter().any(|s| s == "read")
        || requested.iter().any(|s| s != "read" && s != "write")
    {
        errors.push(FieldError::new(
            "scopes",
            "[\"read\"] or [\"read\", \"write\"]",
        ));
    }
    let can_write = requested.iter().any(|s| s == "write");
    if !errors.is_empty() {
        return Err(ApiError::validation(errors));
    }
    confirm_identity(&state, &actor.id, req.password, req.code.as_deref(), false).await?;
    let now = state.clock.now();
    let created_at = time::fmt(now);
    let expires_at = time::fmt(now + chrono::Duration::days(days));
    let mut tx = state.pool.begin_with("BEGIN IMMEDIATE").await?;
    let active: i64 = sqlx::query_scalar(
        "SELECT COUNT(*) FROM personal_tokens WHERE account_id = ? AND revoked_at IS NULL AND expires_at > ?",
    )
    .bind(&actor.id)
    .bind(&created_at)
    .fetch_one(&mut *tx)
    .await?;
    if active >= pat::MAX_ACTIVE {
        return Err(ApiError::conflict("token_limit_reached"));
    }
    let id = uuid::Uuid::now_v7().to_string();
    let secret = pat::new_secret();
    sqlx::query(
        "INSERT INTO personal_tokens (id, account_id, name, token_hash, created_at, expires_at, can_write) VALUES (?, ?, ?, ?, ?, ?, ?)",
    )
    .bind(&id)
    .bind(&actor.id)
    .bind(&name)
    .bind(pat::hash(&secret))
    .bind(&created_at)
    .bind(&expires_at)
    .bind(i64::from(can_write))
    .execute(&mut *tx)
    .await?;
    token_event(&mut tx, &actor.id, "token_created", &id, &created_at).await?;
    tx.commit().await?;
    Ok((
        StatusCode::CREATED,
        Json(json!({
            "id": id,
            "name": name,
            "token": secret,
            "created_at": created_at,
            "expires_at": expires_at,
            "scopes": scopes(can_write),
        })),
    )
        .into_response())
}

pub async fn revoke(
    State(state): State<AppState>,
    MeUser(actor): MeUser,
    Path(id): Path<String>,
) -> ApiResult<StatusCode> {
    let at = state.clock.stamp();
    let mut tx = state.pool.begin_with("BEGIN IMMEDIATE").await?;
    let done = sqlx::query(
        "UPDATE personal_tokens SET revoked_at = ? WHERE id = ? AND account_id = ? AND revoked_at IS NULL",
    )
    .bind(&at)
    .bind(&id)
    .bind(&actor.id)
    .execute(&mut *tx)
    .await?
    .rows_affected();
    if done == 0 {
        return Err(ApiError::not_found());
    }
    token_event(&mut tx, &actor.id, "token_revoked", &id, &at).await?;
    tx.commit().await?;
    Ok(StatusCode::NO_CONTENT)
}
