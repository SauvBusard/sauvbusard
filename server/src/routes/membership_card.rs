use super::admin_users::{load_user, not_on_oneself};
use super::media_common::{check_storage, check_unapproved_card_storage, read_form};
use crate::app::AppState;
use crate::auth::accounts::{admin_event, card_request_event, remove_card};
use crate::auth::extract::{ApiJson, AuthUser, MeUser};
use crate::error::{ApiError, ApiResult, FieldError};
use crate::media::PHOTO_MAX_BYTES;
use crate::media::jpeg::{Role, sanitize};
use crate::photos::membership_card_key;
use axum::Json;
use axum::extract::{Multipart, Path, State};
use axum::http::{HeaderValue, StatusCode, header};
use axum::response::{IntoResponse, Response};
use serde_json::{Value, json};
use sqlx::Row;
use sqlx::sqlite::SqliteRow;
use std::time::Duration;

const UPLOADS_PER_HOUR: u32 = 10;
const REASONS: [&str; 3] = ["unreadable", "invalid", "expired"];

pub fn card_json(r: &SqliteRow) -> Value {
    json!({
        "state": r.get::<String, _>("membership_card_state"),
        "submitted_at": r.get::<Option<String>, _>("membership_card_submitted_at"),
        "resubmit_reason": r.get::<Option<String>, _>("membership_card_resubmit_reason"),
        "requested_at": r.get::<Option<String>, _>("membership_card_requested_at"),
        "verified_at": r.get::<Option<String>, _>("membership_card_verified_at"),
    })
}

pub fn admin_card_json(r: &SqliteRow) -> Value {
    let mut v = card_json(r);
    v["verified_by_pseudonym"] = json!(r.get::<Option<String>, _>("verified_by_pseudonym"));
    v["file_stored"] = json!(r.get::<i64, _>("card_file_stored") == 1);
    v
}

fn image_response(bytes: bytes::Bytes) -> Response {
    let mut res = (StatusCode::OK, bytes).into_response();
    let h = res.headers_mut();
    h.insert(header::CONTENT_TYPE, HeaderValue::from_static("image/jpeg"));
    h.insert(header::CACHE_CONTROL, HeaderValue::from_static("no-store"));
    h.insert(
        header::CONTENT_DISPOSITION,
        HeaderValue::from_static("inline"),
    );
    h.insert(
        header::X_CONTENT_TYPE_OPTIONS,
        HeaderValue::from_static("nosniff"),
    );
    h.insert(
        header::REFERRER_POLICY,
        HeaderValue::from_static("no-referrer"),
    );
    res
}

fn expected(status: &str, card_state: &str) -> ApiResult<()> {
    if matches!(status, "pending" | "active") && card_state != "not_required" {
        Ok(())
    } else {
        Err(ApiError::conflict("membership_card_not_expected"))
    }
}

async fn read_card(state: &AppState, user_id: &str) -> ApiResult<Response> {
    let key: Option<String> =
        sqlx::query_scalar("SELECT membership_card_key FROM users WHERE id = ?")
            .bind(user_id)
            .fetch_optional(&state.pool)
            .await?
            .flatten();
    let bytes = state
        .photos
        .get(&key.ok_or_else(ApiError::not_found)?)
        .await
        .map_err(ApiError::internal)?
        .ok_or_else(ApiError::not_found)?;
    Ok(image_response(bytes))
}

pub async fn get_mine(State(state): State<AppState>, MeUser(actor): MeUser) -> ApiResult<Response> {
    read_card(&state, &actor.id).await
}

pub async fn put_mine(
    State(state): State<AppState>,
    MeUser(actor): MeUser,
    mp: Multipart,
) -> ApiResult<Json<Value>> {
    state
        .limiter
        .check(
            &format!("card:{}", actor.id),
            UPLOADS_PER_HOUR,
            Duration::from_secs(3600),
        )
        .map_err(ApiError::rate_limited)?;
    let (status, card_state): (String, String) =
        sqlx::query_as("SELECT status, membership_card_state FROM users WHERE id = ?")
            .bind(&actor.id)
            .fetch_one(&state.pool)
            .await?;
    if let Some(err) =
        crate::auth::accounts::blocked_for(&mut *state.pool.acquire().await?, &actor.id, &status)
            .await?
    {
        return Err(err);
    }
    expected(&status, &card_state)?;
    let form = read_form(mp, &[("file", PHOTO_MAX_BYTES)]).await?;
    let Some(file) = form.files.get("file").cloned() else {
        return Err(ApiError::validation(vec![FieldError::new(
            "file", "required",
        )]));
    };
    let clean = tokio::task::spawn_blocking(move || sanitize(&file, Role::Image))
        .await
        .map_err(ApiError::internal)??;

    let mut tx = state.pool.begin_with("BEGIN IMMEDIATE").await?;
    let (status, card_state, old_key): (String, String, Option<String>) = sqlx::query_as(
        "SELECT status, membership_card_state, membership_card_key FROM users WHERE id = ?",
    )
    .bind(&actor.id)
    .fetch_one(&mut *tx)
    .await?;
    expected(&status, &card_state)?;
    let len = clean.bytes.len();
    if status == "active" {
        check_storage(&mut tx, &state, len as u64).await?;
    } else {
        check_unapproved_card_storage(&mut tx, &state, len as u64).await?;
    }
    let key = membership_card_key();
    state
        .photos
        .put(&key, clean.bytes.into())
        .await
        .map_err(ApiError::internal)?;
    let written = async {
        sqlx::query(
            "UPDATE users SET membership_card_state = 'submitted', membership_card_key = ?, membership_card_bytes = ?,
             membership_card_submitted_at = ?, membership_card_resubmit_reason = NULL WHERE id = ?",
        )
        .bind(&key)
        .bind(len as i64)
        .bind(state.clock.stamp())
        .bind(&actor.id)
        .execute(&mut *tx)
        .await?;
        let row = sqlx::query(
            "SELECT membership_card_state, membership_card_submitted_at, membership_card_resubmit_reason,
             membership_card_requested_at, membership_card_verified_at FROM users WHERE id = ?",
        )
        .bind(&actor.id)
        .fetch_one(&mut *tx)
        .await?;
        tx.commit().await?;
        Ok::<_, sqlx::Error>(card_json(&row))
    }
    .await;
    let json = match written {
        Ok(j) => j,
        Err(e) => {
            remove_card(state.photos.as_ref(), &key).await;
            return Err(e.into());
        }
    };
    if let Some(old) = old_key {
        remove_card(state.photos.as_ref(), &old).await;
    }
    Ok(Json(json))
}

pub async fn admin_get(
    State(state): State<AppState>,
    AuthUser(actor): AuthUser,
    Path(id): Path<String>,
) -> ApiResult<Response> {
    actor.require_admin_session()?;
    let res = read_card(&state, &id).await?;
    let mut conn = state.pool.acquire().await?;
    admin_event(
        &mut conn,
        (&actor.id, &actor.pseudonym),
        "membership_card_viewed",
        ("user", &id),
        &json!({}),
        &state.clock.stamp(),
    )
    .await?;
    Ok(res)
}

pub async fn admin_verify(
    State(state): State<AppState>,
    AuthUser(actor): AuthUser,
    Path(id): Path<String>,
) -> ApiResult<Json<Value>> {
    actor.require_admin_session()?;
    not_on_oneself(&actor, &id)?;
    let mut tx = state.pool.begin_with("BEGIN IMMEDIATE").await?;
    let (status, card_state): (String, String) =
        sqlx::query_as("SELECT status, membership_card_state FROM users WHERE id = ?")
            .bind(&id)
            .fetch_optional(&mut *tx)
            .await?
            .ok_or_else(ApiError::not_found)?;
    if status != "active" || card_state != "submitted" {
        return Err(ApiError::invalid(
            "membership_card",
            "only a submitted card of an active account can be verified",
        ));
    }
    let at = state.clock.stamp();
    sqlx::query(
        "UPDATE users SET membership_card_state = 'verified', membership_card_verified_at = ?, membership_card_verified_by = ? WHERE id = ?",
    )
    .bind(&at)
    .bind(&actor.id)
    .bind(&id)
    .execute(&mut *tx)
    .await?;
    admin_event(
        &mut tx,
        (&actor.id, &actor.pseudonym),
        "membership_card_verified",
        ("user", &id),
        &json!({}),
        &at,
    )
    .await?;
    tx.commit().await?;
    let mut conn = state.pool.acquire().await?;
    load_user(&mut conn, &id)
        .await?
        .map(Json)
        .ok_or_else(ApiError::not_found)
}

pub async fn admin_request(
    State(state): State<AppState>,
    AuthUser(actor): AuthUser,
    Path(id): Path<String>,
    ApiJson(body): ApiJson<Value>,
) -> ApiResult<Json<Value>> {
    actor.require_admin_session()?;
    not_on_oneself(&actor, &id)?;
    let reason = body
        .get("reason")
        .and_then(Value::as_str)
        .filter(|r| REASONS.contains(r))
        .ok_or_else(|| ApiError::invalid("reason", "must be unreadable, invalid or expired"))?;
    let mut tx = state.pool.begin_with("BEGIN IMMEDIATE").await?;
    let status: String = sqlx::query_scalar("SELECT status FROM users WHERE id = ?")
        .bind(&id)
        .fetch_optional(&mut *tx)
        .await?
        .ok_or_else(ApiError::not_found)?;
    if !matches!(status.as_str(), "pending" | "active") {
        return Err(ApiError::invalid(
            "status",
            "a new card can only be requested from a pending or active account",
        ));
    }
    let at = state.clock.stamp();
    sqlx::query(
        "UPDATE users SET membership_card_state = 'requested', membership_card_resubmit_reason = ?, membership_card_requested_at = ? WHERE id = ?",
    )
    .bind(reason)
    .bind(&at)
    .bind(&id)
    .execute(&mut *tx)
    .await?;
    card_request_event(&mut tx, &id, &actor.id, &at, reason).await?;
    admin_event(
        &mut tx,
        (&actor.id, &actor.pseudonym),
        "membership_card_requested",
        ("user", &id),
        &json!({ "reason": reason }),
        &at,
    )
    .await?;
    tx.commit().await?;
    let mut conn = state.pool.acquire().await?;
    load_user(&mut conn, &id)
        .await?
        .map(Json)
        .ok_or_else(ApiError::not_found)
}

pub async fn approve(
    conn: &mut sqlx::SqliteConnection,
    actor: &crate::domain::actor::Actor,
    id: &str,
    required: bool,
    at: &str,
) -> ApiResult<&'static str> {
    let (card_state, key): (String, Option<String>) =
        sqlx::query_as("SELECT membership_card_state, membership_card_key FROM users WHERE id = ?")
            .bind(id)
            .fetch_one(&mut *conn)
            .await?;
    match card_state.as_str() {
        "submitted" | "verified" => {
            sqlx::query(
                "UPDATE users SET membership_card_state = 'verified', membership_card_verified_at = ?, membership_card_verified_by = ? WHERE id = ?",
            )
            .bind(at)
            .bind(&actor.id)
            .bind(id)
            .execute(&mut *conn)
            .await?;
            Ok("verified")
        }
        "missing" | "requested" if required => Err(ApiError::conflict("membership_card_missing")),
        "missing" | "requested" if key.is_none() => {
            sqlx::query(
                "UPDATE users SET membership_card_state = 'not_required', membership_card_resubmit_reason = NULL WHERE id = ?",
            )
            .bind(id)
            .execute(&mut *conn)
            .await?;
            Ok("not_required")
        }
        "missing" => Ok("missing"),
        "requested" => Ok("requested"),
        _ => Ok("not_required"),
    }
}
