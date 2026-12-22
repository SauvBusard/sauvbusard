use crate::app::AppState;
use crate::auth::extract::{ApiJson, AuthUser};
use crate::domain::community::public_user;
use crate::domain::store::vote_summary;
use crate::domain::time;
use crate::error::{ApiError, ApiResult};
use axum::Json;
use axum::extract::{Path, State};
use serde::Deserialize;
use serde_json::Value;
use sqlx::Row;

#[derive(Deserialize)]
pub struct VoteReq {
    value: i64,
}

pub async fn vote(
    State(state): State<AppState>,
    AuthUser(actor): AuthUser,
    Path(id): Path<String>,
    ApiJson(req): ApiJson<VoteReq>,
) -> ApiResult<Json<Value>> {
    if req.value != 1 && req.value != -1 {
        return Err(ApiError::invalid("value", "must be 1 or -1"));
    }
    let mut tx = state.pool.begin_with("BEGIN IMMEDIATE").await?;
    let obs = sqlx::query("SELECT author_id FROM observations WHERE id = ? AND deleted_at IS NULL")
        .bind(&id)
        .fetch_optional(&mut *tx)
        .await?;
    let Some(obs) = obs else {
        return Err(ApiError::not_found());
    };
    if actor.is_author(obs.get::<Option<String>, _>("author_id").as_deref()) {
        return Err(ApiError::forbidden("own_observation"));
    }
    let existing: i64 =
        sqlx::query_scalar("SELECT COUNT(*) FROM votes WHERE observation_id = ? AND voter_id = ?")
            .bind(&id)
            .bind(&actor.id)
            .fetch_one(&mut *tx)
            .await?;
    if existing == 0 {
        let recent: i64 =
            sqlx::query_scalar("SELECT COUNT(*) FROM votes WHERE voter_id = ? AND created_at > ?")
                .bind(&actor.id)
                .bind(time::offset_now(chrono::Duration::hours(-24)))
                .fetch_one(&mut *tx)
                .await?;
        if recent >= 200 {
            return Err(ApiError::rate_limited(3600));
        }
    }
    let now = time::now();
    sqlx::query(
        "INSERT INTO votes (observation_id, voter_id, value, created_at, updated_at) VALUES (?1, ?2, ?3, ?4, ?4)
         ON CONFLICT(observation_id, voter_id) DO UPDATE SET value = excluded.value, updated_at = excluded.updated_at",
    )
    .bind(&id)
    .bind(&actor.id)
    .bind(req.value)
    .bind(&now)
    .execute(&mut *tx)
    .await?;
    let summary = vote_summary(&mut tx, &id, &actor).await?;
    tx.commit().await?;
    Ok(Json(summary))
}

pub async fn unvote(
    State(state): State<AppState>,
    AuthUser(actor): AuthUser,
    Path(id): Path<String>,
) -> ApiResult<Json<Value>> {
    let mut tx = state.pool.begin_with("BEGIN IMMEDIATE").await?;
    let exists: i64 =
        sqlx::query_scalar("SELECT COUNT(*) FROM observations WHERE id = ? AND deleted_at IS NULL")
            .bind(&id)
            .fetch_one(&mut *tx)
            .await?;
    if exists == 0 {
        return Err(ApiError::not_found());
    }
    sqlx::query("DELETE FROM votes WHERE observation_id = ? AND voter_id = ?")
        .bind(&id)
        .bind(&actor.id)
        .execute(&mut *tx)
        .await?;
    let summary = vote_summary(&mut tx, &id, &actor).await?;
    tx.commit().await?;
    Ok(Json(summary))
}

pub async fn get_user(
    State(state): State<AppState>,
    AuthUser(actor): AuthUser,
    Path(id): Path<String>,
) -> ApiResult<Json<Value>> {
    let mut conn = state.pool.acquire().await?;
    public_user(&mut conn, &id, &actor)
        .await?
        .map(Json)
        .ok_or_else(ApiError::not_found)
}

pub async fn endorse(
    State(state): State<AppState>,
    AuthUser(actor): AuthUser,
    Path(id): Path<String>,
) -> ApiResult<Json<Value>> {
    if id == actor.id {
        return Err(ApiError::forbidden("self_endorsement"));
    }
    let mut tx = state.pool.begin_with("BEGIN IMMEDIATE").await?;
    let exists: i64 = sqlx::query_scalar(
        "SELECT COUNT(*) FROM users WHERE id = ? AND status = 'active' AND deletion_due_at IS NULL",
    )
    .bind(&id)
    .fetch_one(&mut *tx)
    .await?;
    if exists == 0 {
        return Err(ApiError::not_found());
    }
    let already: i64 = sqlx::query_scalar(
        "SELECT COUNT(*) FROM endorsements WHERE user_id = ? AND endorser_id = ?",
    )
    .bind(&id)
    .bind(&actor.id)
    .fetch_one(&mut *tx)
    .await?;
    if already == 0 {
        let recent: i64 = sqlx::query_scalar(
            "SELECT COUNT(*) FROM endorsements WHERE endorser_id = ? AND created_at > ?",
        )
        .bind(&actor.id)
        .bind(time::offset_now(chrono::Duration::hours(-24)))
        .fetch_one(&mut *tx)
        .await?;
        if recent >= 20 {
            return Err(ApiError::rate_limited(3600));
        }
        sqlx::query("INSERT INTO endorsements (user_id, endorser_id, created_at) VALUES (?, ?, ?)")
            .bind(&id)
            .bind(&actor.id)
            .bind(time::now())
            .execute(&mut *tx)
            .await?;
    }
    let user = public_user(&mut tx, &id, &actor)
        .await?
        .ok_or_else(ApiError::not_found)?;
    tx.commit().await?;
    Ok(Json(user))
}

pub async fn unendorse(
    State(state): State<AppState>,
    AuthUser(actor): AuthUser,
    Path(id): Path<String>,
) -> ApiResult<Json<Value>> {
    let mut tx = state.pool.begin_with("BEGIN IMMEDIATE").await?;
    sqlx::query("DELETE FROM endorsements WHERE user_id = ? AND endorser_id = ?")
        .bind(&id)
        .bind(&actor.id)
        .execute(&mut *tx)
        .await?;
    let user = public_user(&mut tx, &id, &actor)
        .await?
        .ok_or_else(ApiError::not_found)?;
    tx.commit().await?;
    Ok(Json(user))
}
