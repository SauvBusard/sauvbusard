use crate::app::AppState;
use crate::auth::accounts::{
    FactorMode, check_second_factor, confirm_identity, erase_user, event, new_recovery_codes,
    other_active_admins, restore_content, revoke_other_families, totp_enabled,
};
use crate::auth::crypto;
use crate::auth::extract::{ApiJson, GraceUser, MeUser};
use crate::auth::me_json;
use crate::domain::time;
use crate::error::{ApiError, ApiResult};
use axum::Json;
use axum::extract::State;
use axum::http::StatusCode;
use serde::Deserialize;
use serde_json::{Value, json};
use sqlx::Row;
use std::time::Duration;

const ISSUER: &str = "SauvBusard";

pub fn throttle(state: &AppState, user_id: &str) -> ApiResult<()> {
    state
        .limiter
        .check(
            &format!("security:{user_id}"),
            state.config.auth_rate_limit_per_min,
            Duration::from_secs(60),
        )
        .map_err(ApiError::rate_limited)
}

#[derive(Deserialize)]
pub struct PasswordConfirm {
    password: String,
    code: Option<String>,
}

#[derive(Deserialize)]
pub struct TotpCode {
    code: String,
}

pub async fn regenerate_codes(
    State(state): State<AppState>,
    MeUser(actor): MeUser,
    ApiJson(req): ApiJson<PasswordConfirm>,
) -> ApiResult<Json<Value>> {
    throttle(&state, &actor.id)?;
    confirm_identity(&state, &actor.id, req.password, req.code.as_deref(), false).await?;
    let at = state.clock.stamp();
    let mut tx = state.pool.begin_with("BEGIN IMMEDIATE").await?;
    let codes = new_recovery_codes(&state, &mut tx, &actor.id, &at).await?;
    event(&mut tx, &actor.id, "recovery_codes_regenerated", None, &at).await?;
    tx.commit().await?;
    Ok(Json(json!({ "recovery_codes": codes })))
}

pub async fn setup_totp(
    State(state): State<AppState>,
    MeUser(actor): MeUser,
    ApiJson(req): ApiJson<PasswordConfirm>,
) -> ApiResult<Json<Value>> {
    throttle(&state, &actor.id)?;
    crate::auth::accounts::check_password(&state, &actor.id, req.password).await?;
    let keys = state.keys()?;
    let mut tx = state.pool.begin_with("BEGIN IMMEDIATE").await?;
    if totp_enabled(&mut tx, &actor.id).await? {
        return Err(ApiError::invalid("2fa", "already enabled"));
    }
    let secret = crypto::new_totp_secret();
    let encrypted = keys
        .encrypt(&actor.id, &secret)
        .map_err(ApiError::internal)?;
    sqlx::query("UPDATE users SET totp_pending_secret = ? WHERE id = ?")
        .bind(encrypted)
        .bind(&actor.id)
        .execute(&mut *tx)
        .await?;
    tx.commit().await?;
    let b32 = crypto::base32_encode(&secret).to_ascii_uppercase();
    Ok(Json(json!({
        "secret": b32,
        "otpauth_uri": format!(
            "otpauth://totp/{ISSUER}:{}?secret={b32}&issuer={ISSUER}&algorithm=SHA1&digits=6&period=30",
            actor.pseudonym
        ),
    })))
}

pub async fn enable_totp(
    State(state): State<AppState>,
    MeUser(actor): MeUser,
    ApiJson(req): ApiJson<TotpCode>,
) -> ApiResult<Json<Value>> {
    throttle(&state, &actor.id)?;
    let at = state.clock.stamp();
    let mut tx = state.pool.begin_with("BEGIN IMMEDIATE").await?;
    let row = sqlx::query("SELECT totp_pending_secret, totp_enabled_at FROM users WHERE id = ?")
        .bind(&actor.id)
        .fetch_one(&mut *tx)
        .await?;
    if row.get::<Option<String>, _>("totp_enabled_at").is_some() {
        return Err(ApiError::invalid("2fa", "already enabled"));
    }
    let Some(pending) = row.get::<Option<String>, _>("totp_pending_secret") else {
        return Err(ApiError::invalid("code", "start with /me/2fa/setup"));
    };
    let ok = check_second_factor(&state, &mut tx, &actor.id, &req.code, FactorMode::Enrol).await?;
    if !ok {
        tx.commit().await?;
        return Err(ApiError::unauthorized("mfa_invalid"));
    }
    sqlx::query(
        "UPDATE users SET totp_secret = ?, totp_pending_secret = NULL, totp_enabled_at = ?, updated_at = ? WHERE id = ?",
    )
    .bind(pending)
    .bind(&at)
    .bind(&at)
    .bind(&actor.id)
    .execute(&mut *tx)
    .await?;
    let codes = new_recovery_codes(&state, &mut tx, &actor.id, &at).await?;
    revoke_other_families(&mut tx, &actor.id, &actor.sid, &at).await?;
    sqlx::query("UPDATE refresh_tokens SET mfa = 1 WHERE family_id = ? AND user_id = ?")
        .bind(&actor.sid)
        .bind(&actor.id)
        .execute(&mut *tx)
        .await?;
    event(&mut tx, &actor.id, "mfa_enabled", None, &at).await?;
    tx.commit().await?;
    Ok(Json(json!({ "recovery_codes": codes })))
}

pub async fn disable_totp(
    State(state): State<AppState>,
    MeUser(actor): MeUser,
    ApiJson(req): ApiJson<PasswordConfirm>,
) -> ApiResult<StatusCode> {
    throttle(&state, &actor.id)?;
    confirm_identity(&state, &actor.id, req.password, req.code.as_deref(), true).await?;
    let at = state.clock.stamp();
    let mut tx = state.pool.begin_with("BEGIN IMMEDIATE").await?;
    if !totp_enabled(&mut tx, &actor.id).await? {
        return Err(ApiError::invalid("2fa", "not enabled"));
    }
    sqlx::query(
        "UPDATE users SET totp_secret = NULL, totp_pending_secret = NULL, totp_enabled_at = NULL, totp_last_step = NULL, updated_at = ? WHERE id = ?",
    )
    .bind(&at)
    .bind(&actor.id)
    .execute(&mut *tx)
    .await?;
    revoke_other_families(&mut tx, &actor.id, &actor.sid, &at).await?;
    sqlx::query("UPDATE refresh_tokens SET mfa = 0 WHERE family_id = ? AND user_id = ?")
        .bind(&actor.sid)
        .bind(&actor.id)
        .execute(&mut *tx)
        .await?;
    event(&mut tx, &actor.id, "mfa_disabled", None, &at).await?;
    tx.commit().await?;
    Ok(StatusCode::NO_CONTENT)
}

pub async fn security_events(
    State(state): State<AppState>,
    MeUser(actor): MeUser,
) -> ApiResult<Json<Value>> {
    let since = time::fmt(state.clock.now() - chrono::Duration::days(365));
    let rows = sqlx::query(
        "SELECT kind, at, actor_id, reason, target_type, target_id, membership_card_reason, token_name, token_action FROM account_events WHERE user_id = ? AND at >= ? ORDER BY at DESC, rowid DESC",
    )
    .bind(&actor.id)
    .bind(since)
    .fetch_all(&state.pool)
    .await?;
    Ok(Json(Value::Array(
        rows.iter()
            .map(|r| {
                let by = r.get::<Option<String>, _>("actor_id");
                let mut event = json!({
                    "kind": r.get::<String, _>("kind"),
                    "at": r.get::<String, _>("at"),
                    "by_admin": by.is_some_and(|a| a != actor.id),
                });
                for key in [
                    "reason",
                    "target_type",
                    "target_id",
                    "membership_card_reason",
                    "token_name",
                    "token_action",
                ] {
                    if let Some(v) = r.get::<Option<String>, _>(key) {
                        event[key] = Value::String(v);
                    }
                }
                if r.get::<Option<String>, _>("target_type").as_deref() == Some("grade") {
                    event["role"] = event["target_id"].clone();
                }
                event
            })
            .collect(),
    )))
}

pub async fn cancel_deletion(
    State(state): State<AppState>,
    GraceUser(actor): GraceUser,
) -> ApiResult<Json<Value>> {
    let at = state.clock.stamp();
    let mut tx = state.pool.begin_with("BEGIN IMMEDIATE").await?;
    let requested: Option<String> =
        sqlx::query_scalar("SELECT deletion_requested_at FROM users WHERE id = ?")
            .bind(&actor.id)
            .fetch_one(&mut *tx)
            .await?;
    let Some(requested) = requested else {
        return Err(ApiError::not_found());
    };
    sqlx::query(
        "UPDATE users SET deletion_requested_at = NULL, deletion_due_at = NULL, deletion_mode = NULL, updated_at = ? WHERE id = ?",
    )
    .bind(&at)
    .bind(&actor.id)
    .execute(&mut *tx)
    .await?;
    crate::history::begin_as(&mut tx, &actor, &at).await?;
    restore_content(&mut tx, &actor.id, &requested, &at).await?;
    event(&mut tx, &actor.id, "deletion_cancelled", None, &at).await?;
    let me = me_json(
        &mut tx,
        &actor.id,
        (
            &state.config.privacy_policy_version,
            &state.config.terms_version,
        ),
        actor.mfa,
    )
    .await?;
    crate::history::commit(tx).await?;
    Ok(Json(me))
}

pub async fn confirm_deletion(
    State(state): State<AppState>,
    GraceUser(actor): GraceUser,
    ApiJson(req): ApiJson<PasswordConfirm>,
) -> ApiResult<StatusCode> {
    throttle(&state, &actor.id)?;
    let mode: Option<String> = sqlx::query_scalar("SELECT deletion_mode FROM users WHERE id = ?")
        .bind(&actor.id)
        .fetch_one(&state.pool)
        .await?;
    let Some(mode) = mode else {
        return Err(ApiError::not_found());
    };
    confirm_identity(&state, &actor.id, req.password, req.code.as_deref(), false).await?;
    let mut conn = state.pool.acquire().await?;
    if actor.is_admin() && other_active_admins(&mut conn, &actor.id).await? == 0 {
        return Err(ApiError::invalid(
            "role",
            "at least one active administrator must remain",
        ));
    }
    drop(conn);
    erase_user(&state.pool, state.photos.as_ref(), &actor.id, &mode).await?;
    Ok(StatusCode::NO_CONTENT)
}
