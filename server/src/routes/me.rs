use crate::app::AppState;
use crate::auth::extract::{ApiJson, AuthUser};
use crate::auth::{issue_pair, me_json, password, record_consent, valid_password, valid_pseudonym};
use crate::domain::time;
use crate::domain::{nests, observations};
use crate::error::{ApiError, ApiResult, FieldError};
use crate::photos::{full_key, thumb_key};
use axum::Json;
use axum::extract::State;
use axum::http::{HeaderValue, StatusCode, header};
use axum::response::{IntoResponse, Response};
use serde::Deserialize;
use serde_json::{Value, json};
use sqlx::Row;

pub async fn get(
    State(state): State<AppState>,
    AuthUser(actor): AuthUser,
) -> ApiResult<Json<Value>> {
    let mut conn = state.pool.acquire().await?;
    let now = time::now();
    sqlx::query("UPDATE users SET last_seen_at = ? WHERE id = ?")
        .bind(&now)
        .bind(&actor.id)
        .execute(&mut *conn)
        .await?;
    Ok(Json(
        me_json(&mut conn, &actor.id, &state.config.privacy_policy_version).await?,
    ))
}

pub async fn patch(
    State(state): State<AppState>,
    AuthUser(actor): AuthUser,
    ApiJson(body): ApiJson<Value>,
) -> ApiResult<Json<Value>> {
    let mut errors = Vec::new();
    let pseudonym = match body.get("pseudonym") {
        None | Some(Value::Null) => None,
        Some(Value::String(s)) if valid_pseudonym(s) => Some(s.clone()),
        Some(_) => {
            errors.push(FieldError::new(
                "pseudonym",
                "3 to 32 characters among letters, digits, _ . -",
            ));
            None
        }
    };
    let display = match body.get("display_name") {
        None => None,
        Some(Value::Null) => Some(None),
        Some(Value::String(s)) if s.chars().count() <= 64 => {
            Some(Some(s.clone()).filter(|s| !s.trim().is_empty()))
        }
        Some(_) => {
            errors.push(FieldError::new("display_name", "at most 64 characters"));
            None
        }
    };
    let locale = match body.get("locale") {
        None | Some(Value::Null) => None,
        Some(Value::String(s)) if s == "fr" || s == "en" => Some(s.clone()),
        Some(_) => {
            errors.push(FieldError::new("locale", "must be fr or en"));
            None
        }
    };
    if !errors.is_empty() {
        return Err(ApiError::validation(errors));
    }
    let mut tx = state.pool.begin_with("BEGIN IMMEDIATE").await?;
    if let Some(p) = &pseudonym {
        let taken: i64 =
            sqlx::query_scalar("SELECT COUNT(*) FROM users WHERE pseudonym = ? AND id != ?")
                .bind(p)
                .bind(&actor.id)
                .fetch_one(&mut *tx)
                .await?;
        if taken > 0 {
            return Err(ApiError::conflict("pseudonym_taken"));
        }
        sqlx::query("UPDATE users SET pseudonym = ? WHERE id = ?")
            .bind(p)
            .bind(&actor.id)
            .execute(&mut *tx)
            .await?;
    }
    if let Some(d) = &display {
        sqlx::query("UPDATE users SET display_name = ? WHERE id = ?")
            .bind(d)
            .bind(&actor.id)
            .execute(&mut *tx)
            .await?;
    }
    if let Some(l) = &locale {
        sqlx::query("UPDATE users SET locale = ? WHERE id = ?")
            .bind(l)
            .bind(&actor.id)
            .execute(&mut *tx)
            .await?;
    }
    sqlx::query("UPDATE users SET updated_at = ? WHERE id = ?")
        .bind(time::now())
        .bind(&actor.id)
        .execute(&mut *tx)
        .await?;
    let me = me_json(&mut tx, &actor.id, &state.config.privacy_policy_version).await?;
    tx.commit().await?;
    Ok(Json(me))
}

#[derive(Deserialize)]
pub struct DeleteReq {
    password: String,
    observations: String,
}

pub async fn delete(
    State(state): State<AppState>,
    AuthUser(actor): AuthUser,
    ApiJson(req): ApiJson<DeleteReq>,
) -> ApiResult<StatusCode> {
    if req.observations != "anonymise" && req.observations != "delete" {
        return Err(ApiError::invalid(
            "observations",
            "must be anonymise or delete",
        ));
    }
    let hash: String = sqlx::query_scalar("SELECT password_hash FROM users WHERE id = ?")
        .bind(&actor.id)
        .fetch_one(&state.pool)
        .await?;
    if !password::verify(req.password, hash).await {
        return Err(ApiError::unauthorized("invalid_credentials"));
    }
    let mut tx = state.pool.begin_with("BEGIN IMMEDIATE").await?;
    let mut photo_ids: Vec<String> = Vec::new();
    if req.observations == "delete" {
        photo_ids = sqlx::query_scalar(
            "SELECT id FROM photos WHERE author_id = ?1
             OR observation_id IN (SELECT id FROM observations WHERE author_id = ?1)
             OR nest_id IN (SELECT id FROM nests WHERE author_id = ?1)",
        )
        .bind(&actor.id)
        .fetch_all(&mut *tx)
        .await?;
        sqlx::query("DELETE FROM observations WHERE author_id = ?")
            .bind(&actor.id)
            .execute(&mut *tx)
            .await?;
        sqlx::query("DELETE FROM nests WHERE author_id = ?")
            .bind(&actor.id)
            .execute(&mut *tx)
            .await?;
        sqlx::query("DELETE FROM nest_visits WHERE author_id = ?")
            .bind(&actor.id)
            .execute(&mut *tx)
            .await?;
        sqlx::query("DELETE FROM nest_chicks WHERE author_id = ?")
            .bind(&actor.id)
            .execute(&mut *tx)
            .await?;
        sqlx::query("DELETE FROM photos WHERE author_id = ?")
            .bind(&actor.id)
            .execute(&mut *tx)
            .await?;
    }
    sqlx::query(
        "DELETE FROM nest_farmer_contacts WHERE nest_id IN (SELECT id FROM nests WHERE author_id = ?)",
    )
    .bind(&actor.id)
    .execute(&mut *tx)
    .await?;
    sqlx::query("DELETE FROM users WHERE id = ?")
        .bind(&actor.id)
        .execute(&mut *tx)
        .await?;
    tx.commit().await?;
    for id in photo_ids {
        let _ = state.photos.delete(&full_key(&id)).await;
        let _ = state.photos.delete(&thumb_key(&id)).await;
    }
    Ok(StatusCode::NO_CONTENT)
}

#[derive(Deserialize)]
pub struct PasswordReq {
    current_password: String,
    new_password: String,
}

pub async fn change_password(
    State(state): State<AppState>,
    AuthUser(actor): AuthUser,
    ApiJson(req): ApiJson<PasswordReq>,
) -> ApiResult<Json<Value>> {
    let hash: String = sqlx::query_scalar("SELECT password_hash FROM users WHERE id = ?")
        .bind(&actor.id)
        .fetch_one(&state.pool)
        .await?;
    if !password::verify(req.current_password, hash).await {
        return Err(ApiError::unauthorized("invalid_credentials"));
    }
    if !valid_password(&req.new_password) {
        return Err(ApiError::invalid("new_password", "10 to 128 characters"));
    }
    let new_hash = password::hash(req.new_password)
        .await
        .map_err(ApiError::internal)?;
    let now = time::now();
    let mut tx = state.pool.begin_with("BEGIN IMMEDIATE").await?;
    sqlx::query("UPDATE users SET password_hash = ?, updated_at = ? WHERE id = ?")
        .bind(new_hash)
        .bind(&now)
        .bind(&actor.id)
        .execute(&mut *tx)
        .await?;
    sqlx::query(
        "UPDATE refresh_tokens SET revoked_at = ? WHERE user_id = ? AND revoked_at IS NULL",
    )
    .bind(&now)
    .bind(&actor.id)
    .execute(&mut *tx)
    .await?;
    let family = uuid::Uuid::now_v7().to_string();
    let pair = issue_pair(&state, &mut tx, &actor.id, actor.role.as_str(), &family).await?;
    tx.commit().await?;
    Ok(Json(pair))
}

pub async fn list_consents(
    State(state): State<AppState>,
    AuthUser(actor): AuthUser,
) -> ApiResult<Json<Value>> {
    let rows = sqlx::query("SELECT privacy_policy_version, accepted_at FROM consents WHERE user_id = ? ORDER BY accepted_at DESC, rowid DESC")
        .bind(&actor.id)
        .fetch_all(&state.pool)
        .await?;
    Ok(Json(Value::Array(rows.iter().map(consent_json).collect())))
}

fn consent_json(r: &sqlx::sqlite::SqliteRow) -> Value {
    json!({
        "privacy_policy_version": r.get::<String, _>("privacy_policy_version"),
        "accepted_at": r.get::<String, _>("accepted_at"),
    })
}

#[derive(Deserialize)]
pub struct ConsentReq {
    privacy_policy_version: String,
}

pub async fn give_consent(
    State(state): State<AppState>,
    AuthUser(actor): AuthUser,
    ApiJson(req): ApiJson<ConsentReq>,
) -> ApiResult<Response> {
    if req.privacy_policy_version != state.config.privacy_policy_version {
        return Err(
            ApiError::code(StatusCode::UNPROCESSABLE_ENTITY, "consent_version_mismatch").detail(
                format!("current version is {}", state.config.privacy_policy_version),
            ),
        );
    }
    let mut tx = state.pool.begin_with("BEGIN IMMEDIATE").await?;
    record_consent(&mut tx, &actor.id, &req.privacy_policy_version).await?;
    let row = sqlx::query("SELECT privacy_policy_version, accepted_at FROM consents WHERE user_id = ? AND privacy_policy_version = ?")
        .bind(&actor.id)
        .bind(&req.privacy_policy_version)
        .fetch_one(&mut *tx)
        .await?;
    tx.commit().await?;
    Ok((StatusCode::CREATED, Json(consent_json(&row))).into_response())
}

pub async fn export(
    State(state): State<AppState>,
    AuthUser(actor): AuthUser,
) -> ApiResult<Response> {
    let mut conn = state.pool.acquire().await?;
    let grid = state.blur_grid();
    let mut obs = Vec::new();
    for row in sqlx::query(sqlx::AssertSqlSafe(format!(
        "{} WHERE o.author_id = ? ORDER BY o.created_at, o.id",
        observations::SELECT
    )))
    .bind(&actor.id)
    .fetch_all(&mut *conn)
    .await?
    {
        obs.push(observations::view_row(&mut conn, &row, &actor, grid, false).await?);
    }
    let mut nest_list = Vec::new();
    for row in sqlx::query(sqlx::AssertSqlSafe(format!(
        "{} WHERE n.author_id = ? ORDER BY n.created_at, n.id",
        nests::SELECT
    )))
    .bind(&actor.id)
    .fetch_all(&mut *conn)
    .await?
    {
        nest_list.push(nests::view_row(&mut conn, &row, &actor, grid).await?.0);
    }
    let visits: Vec<Value> =
        sqlx::query("SELECT * FROM nest_visits WHERE author_id = ? ORDER BY created_at, id")
            .bind(&actor.id)
            .fetch_all(&mut *conn)
            .await?
            .iter()
            .map(|r| nests::visit_json(r, true))
            .collect();
    let chicks: Vec<Value> =
        sqlx::query("SELECT * FROM nest_chicks WHERE author_id = ? ORDER BY created_at, id")
            .bind(&actor.id)
            .fetch_all(&mut *conn)
            .await?
            .iter()
            .map(nests::chick_json)
            .collect();
    let votes: Vec<Value> = sqlx::query("SELECT observation_id, value, updated_at FROM votes WHERE voter_id = ? ORDER BY created_at")
        .bind(&actor.id)
        .fetch_all(&mut *conn)
        .await?
        .iter()
        .map(|r| json!({"observation_id": r.get::<String, _>("observation_id"), "value": r.get::<i64, _>("value"), "updated_at": r.get::<String, _>("updated_at")}))
        .collect();
    let given: Vec<Value> = sqlx::query("SELECT user_id, created_at FROM endorsements WHERE endorser_id = ? ORDER BY created_at")
        .bind(&actor.id)
        .fetch_all(&mut *conn)
        .await?
        .iter()
        .map(|r| json!({"user_id": r.get::<String, _>("user_id"), "created_at": r.get::<String, _>("created_at")}))
        .collect();
    let received: i64 = sqlx::query_scalar("SELECT COUNT(*) FROM endorsements WHERE user_id = ?")
        .bind(&actor.id)
        .fetch_one(&mut *conn)
        .await?;
    let consents: Vec<Value> = sqlx::query("SELECT privacy_policy_version, accepted_at FROM consents WHERE user_id = ? ORDER BY accepted_at DESC, rowid DESC")
        .bind(&actor.id)
        .fetch_all(&mut *conn)
        .await?
        .iter()
        .map(consent_json)
        .collect();
    let user = me_json(&mut conn, &actor.id, &state.config.privacy_policy_version).await?;
    let body = json!({
        "generated_at": time::now(),
        "user": user,
        "consents": consents,
        "observations": obs,
        "nests": nest_list,
        "nest_visits": visits,
        "nest_chicks": chicks,
        "votes": votes,
        "endorsements_given": given,
        "endorsements_received_count": received,
    });
    let mut res = Json(body).into_response();
    res.headers_mut().insert(
        header::CONTENT_DISPOSITION,
        HeaderValue::from_static("attachment; filename=\"sauvbusard-export.json\""),
    );
    Ok(res)
}
