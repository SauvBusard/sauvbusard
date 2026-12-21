pub mod extract;
pub mod limiter;
pub mod password;
pub mod token;

use crate::app::AppState;
use crate::domain::time;
use crate::error::{ApiError, ApiResult, FieldError};
use axum::Json;
use axum::extract::State;
use axum::http::StatusCode;
use axum::response::{IntoResponse, Response};
use extract::{ApiJson, ClientIp};
use serde::Deserialize;
use serde_json::{Value, json};
use sqlx::SqliteConnection;
use std::time::Duration;

pub fn valid_email(s: &str) -> bool {
    if s.len() > 254 || s.chars().any(|c| c.is_whitespace() || c.is_control()) {
        return false;
    }
    let mut parts = s.split('@');
    match (parts.next(), parts.next(), parts.next()) {
        (Some(l), Some(d), None) => {
            !l.is_empty() && d.contains('.') && !d.starts_with('.') && !d.ends_with('.')
        }
        _ => false,
    }
}

pub fn valid_pseudonym(s: &str) -> bool {
    let n = s.chars().count();
    (3..=32).contains(&n)
        && s.chars()
            .all(|c| c.is_ascii_alphanumeric() || matches!(c, '_' | '.' | '-'))
}

pub fn valid_password(s: &str) -> bool {
    (10..=128).contains(&s.chars().count())
}

pub async fn me_json(
    conn: &mut SqliteConnection,
    id: &str,
    current_version: &str,
) -> Result<Value, sqlx::Error> {
    let u = sqlx::query!(
        r#"SELECT id AS "id!", email, pseudonym, display_name, role, locale, created_at FROM users WHERE id = ?"#,
        id
    )
    .fetch_one(&mut *conn)
    .await?;
    let sectors = if u.role == "coordinator" {
        sqlx::query_scalar!(
            r#"SELECT sector_id FROM sector_coordinators WHERE user_id = ? ORDER BY sector_id"#,
            id
        )
        .fetch_all(&mut *conn)
        .await?
    } else {
        Vec::new()
    };
    let latest = sqlx::query_scalar!(
        "SELECT privacy_policy_version FROM consents WHERE user_id = ? ORDER BY accepted_at DESC, rowid DESC LIMIT 1",
        id
    )
    .fetch_optional(&mut *conn)
    .await?;
    let accepted_current = sqlx::query_scalar!(
        r#"SELECT COUNT(*) AS "n!: i64" FROM consents WHERE user_id = ? AND privacy_policy_version = ?"#,
        id,
        current_version
    )
    .fetch_one(&mut *conn)
    .await?
        > 0;
    Ok(json!({
        "id": u.id,
        "email": u.email,
        "pseudonym": u.pseudonym,
        "display_name": u.display_name,
        "role": u.role,
        "locale": u.locale,
        "created_at": u.created_at,
        "coordinator_sector_ids": sectors,
        "accepted_privacy_policy_version": latest,
        "consent_required": !accepted_current,
    }))
}

pub async fn issue_pair(
    state: &AppState,
    conn: &mut SqliteConnection,
    user_id: &str,
    role: &str,
    family_id: &str,
) -> ApiResult<Value> {
    let refresh = token::new_refresh_token();
    let hash = token::hash_refresh(&refresh);
    let issued = time::now();
    let expires = time::offset_now(chrono::Duration::days(30));
    sqlx::query!(
        "INSERT INTO refresh_tokens (token_hash, user_id, family_id, issued_at, expires_at) VALUES (?, ?, ?, ?, ?)",
        hash,
        user_id,
        family_id,
        issued,
        expires
    )
    .execute(&mut *conn)
    .await?;
    let access = token::issue_access(
        state.config.jwt_secret_bytes(),
        user_id,
        role,
        state.config.access_token_ttl_s,
    )
    .map_err(ApiError::internal)?;
    let me = me_json(conn, user_id, &state.config.privacy_policy_version).await?;
    Ok(json!({
        "access_token": access,
        "refresh_token": refresh,
        "token_type": "Bearer",
        "expires_in": state.config.access_token_ttl_s,
        "user": me,
    }))
}

fn throttle(state: &AppState, ip: &str, scope: &str) -> ApiResult<()> {
    state
        .limiter
        .check(
            &format!("{scope}:{ip}"),
            state.config.auth_rate_limit_per_min,
            Duration::from_secs(60),
        )
        .map_err(ApiError::rate_limited)
}

#[derive(Deserialize)]
pub struct RegisterReq {
    email: String,
    pseudonym: String,
    password: String,
    display_name: Option<String>,
    accepted_privacy_policy_version: String,
}

pub async fn register(
    State(state): State<AppState>,
    ClientIp(ip): ClientIp,
    ApiJson(req): ApiJson<RegisterReq>,
) -> ApiResult<Response> {
    throttle(&state, &ip, "auth")?;
    let mut errors = Vec::new();
    let email = req.email.trim().to_string();
    if !valid_email(&email) {
        errors.push(FieldError::new("email", "invalid email"));
    }
    if !valid_pseudonym(&req.pseudonym) {
        errors.push(FieldError::new(
            "pseudonym",
            "3 to 32 characters among letters, digits, _ . -",
        ));
    }
    if !valid_password(&req.password) {
        errors.push(FieldError::new("password", "10 to 128 characters"));
    }
    if req
        .display_name
        .as_ref()
        .is_some_and(|d| d.chars().count() > 64)
    {
        errors.push(FieldError::new("display_name", "at most 64 characters"));
    }
    if !errors.is_empty() {
        return Err(ApiError::validation(errors));
    }
    if req.accepted_privacy_policy_version != state.config.privacy_policy_version {
        return Err(
            ApiError::code(StatusCode::UNPROCESSABLE_ENTITY, "consent_version_mismatch").detail(
                format!("current version is {}", state.config.privacy_policy_version),
            ),
        );
    }
    let hash = password::hash(req.password.clone())
        .await
        .map_err(ApiError::internal)?;
    let id = uuid::Uuid::now_v7().to_string();
    let now = time::now();
    let display_name = req.display_name.filter(|d| !d.trim().is_empty());
    let mut tx = state.pool.begin_with("BEGIN IMMEDIATE").await?;
    let email_taken = sqlx::query_scalar!(
        r#"SELECT COUNT(*) AS "n!: i64" FROM users WHERE email = ?"#,
        email
    )
    .fetch_one(&mut *tx)
    .await?
        > 0;
    if email_taken {
        return Err(ApiError::conflict("email_taken"));
    }
    let pseudo_taken = sqlx::query_scalar!(
        r#"SELECT COUNT(*) AS "n!: i64" FROM users WHERE pseudonym = ?"#,
        req.pseudonym
    )
    .fetch_one(&mut *tx)
    .await?
        > 0;
    if pseudo_taken {
        return Err(ApiError::conflict("pseudonym_taken"));
    }
    sqlx::query!(
        "INSERT INTO users (id, email, pseudonym, display_name, password_hash, role, locale, created_at, updated_at, last_seen_at)
         VALUES (?, ?, ?, ?, ?, 'observer', 'fr', ?, ?, ?)",
        id,
        email,
        req.pseudonym,
        display_name,
        hash,
        now,
        now,
        now
    )
    .execute(&mut *tx)
    .await?;
    record_consent(&mut tx, &id, &state.config.privacy_policy_version).await?;
    let family = uuid::Uuid::now_v7().to_string();
    let pair = issue_pair(&state, &mut tx, &id, "observer", &family).await?;
    tx.commit().await?;
    Ok((StatusCode::CREATED, Json(pair)).into_response())
}

pub async fn record_consent(
    conn: &mut SqliteConnection,
    user_id: &str,
    version: &str,
) -> Result<(), sqlx::Error> {
    let id = uuid::Uuid::now_v7().to_string();
    let now = time::now();
    sqlx::query!(
        "INSERT OR IGNORE INTO consents (id, user_id, privacy_policy_version, accepted_at) VALUES (?, ?, ?, ?)",
        id,
        user_id,
        version,
        now
    )
    .execute(conn)
    .await?;
    Ok(())
}

#[derive(Deserialize)]
pub struct LoginReq {
    email: String,
    password: String,
}

pub async fn login(
    State(state): State<AppState>,
    ClientIp(ip): ClientIp,
    ApiJson(req): ApiJson<LoginReq>,
) -> ApiResult<Response> {
    throttle(&state, &ip, "auth")?;
    let user = sqlx::query!(
        r#"SELECT id AS "id!", password_hash, role FROM users WHERE email = ?"#,
        req.email
    )
    .fetch_optional(&state.pool)
    .await?;
    let Some(user) = user else {
        let _ = password::hash(req.password).await;
        return Err(ApiError::unauthorized("invalid_credentials"));
    };
    if !password::verify(req.password, user.password_hash).await {
        return Err(ApiError::unauthorized("invalid_credentials"));
    }
    let mut tx = state.pool.begin_with("BEGIN IMMEDIATE").await?;
    let now = time::now();
    sqlx::query!(
        "UPDATE users SET last_seen_at = ? WHERE id = ?",
        now,
        user.id
    )
    .execute(&mut *tx)
    .await?;
    let family = uuid::Uuid::now_v7().to_string();
    let pair = issue_pair(&state, &mut tx, &user.id, &user.role, &family).await?;
    tx.commit().await?;
    Ok(Json(pair).into_response())
}

#[derive(Deserialize)]
pub struct RefreshReq {
    refresh_token: String,
}

pub async fn refresh(
    State(state): State<AppState>,
    ApiJson(req): ApiJson<RefreshReq>,
) -> ApiResult<Response> {
    let hash = token::hash_refresh(&req.refresh_token);
    let mut tx = state.pool.begin_with("BEGIN IMMEDIATE").await?;
    let row = sqlx::query!(
        "SELECT user_id, family_id, expires_at, revoked_at FROM refresh_tokens WHERE token_hash = ?",
        hash
    )
    .fetch_optional(&mut *tx)
    .await?;
    let Some(row) = row else {
        return Err(ApiError::unauthorized("refresh_invalid"));
    };
    let now = time::now();
    if row.revoked_at.is_some() {
        sqlx::query!(
            "UPDATE refresh_tokens SET revoked_at = ? WHERE family_id = ? AND revoked_at IS NULL",
            now,
            row.family_id
        )
        .execute(&mut *tx)
        .await?;
        tx.commit().await?;
        return Err(ApiError::unauthorized("refresh_reused"));
    }
    if row.expires_at <= now {
        return Err(ApiError::unauthorized("refresh_invalid"));
    }
    sqlx::query!(
        "UPDATE refresh_tokens SET revoked_at = ? WHERE token_hash = ?",
        now,
        hash
    )
    .execute(&mut *tx)
    .await?;
    let role = sqlx::query_scalar!("SELECT role FROM users WHERE id = ?", row.user_id)
        .fetch_one(&mut *tx)
        .await?;
    sqlx::query!(
        "UPDATE users SET last_seen_at = ? WHERE id = ?",
        now,
        row.user_id
    )
    .execute(&mut *tx)
    .await?;
    let pair = issue_pair(&state, &mut tx, &row.user_id, &role, &row.family_id).await?;
    tx.commit().await?;
    Ok(Json(pair).into_response())
}

pub async fn logout(
    State(state): State<AppState>,
    ApiJson(req): ApiJson<RefreshReq>,
) -> ApiResult<StatusCode> {
    let hash = token::hash_refresh(&req.refresh_token);
    let now = time::now();
    sqlx::query!(
        "UPDATE refresh_tokens SET revoked_at = ? WHERE revoked_at IS NULL AND family_id IN (SELECT family_id FROM refresh_tokens WHERE token_hash = ?)",
        now,
        hash
    )
    .execute(&state.pool)
    .await?;
    Ok(StatusCode::NO_CONTENT)
}
