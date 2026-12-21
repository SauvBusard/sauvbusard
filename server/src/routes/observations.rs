use super::util::*;
use crate::app::AppState;
use crate::auth::extract::{ApiJson, AuthUser};
use crate::domain::observations::{self as obs, ListFilter, Outcome};
use crate::error::{ApiError, ApiResult};
use axum::Json;
use axum::extract::{Path, Query, State};
use axum::http::StatusCode;
use axum::response::{IntoResponse, Response};
use serde_json::Value;

pub async fn list(
    State(state): State<AppState>,
    AuthUser(actor): AuthUser,
    Query(p): Query<Params>,
) -> ApiResult<Json<Value>> {
    let author = if flag(&p, "mine")? {
        Some(actor.id.clone())
    } else {
        p.get("author_id").cloned()
    };
    let filter = ListFilter {
        bbox: bbox(&p)?,
        species: species(&p)?,
        from: time_bound(&p, "from", false)?,
        to: time_bound(&p, "to", true)?,
        breeding_min: int(&p, "breeding_min")?,
        author_id: author,
        sector_id: p.get("sector_id").cloned(),
        limit: limit(&p, 100, 500)?,
        cursor: pair_cursor(&p)?,
    };
    let (items, next) = obs::list(&state, &actor, filter).await?;
    Ok(Json(page(items, next)))
}

async fn current(
    state: &AppState,
    actor: &crate::domain::actor::Actor,
    id: &str,
) -> ApiResult<Value> {
    obs::load(state, actor, id, false, true)
        .await?
        .ok_or_else(ApiError::not_found)
}

pub async fn create(
    State(state): State<AppState>,
    AuthUser(actor): AuthUser,
    ApiJson(body): ApiJson<Value>,
) -> ApiResult<Response> {
    let (id, outcome) = obs::write(&state, &actor, &body).await?;
    let record = current(&state, &actor, &id).await?;
    let status = match outcome {
        Outcome::Applied => StatusCode::CREATED,
        Outcome::Stale => StatusCode::OK,
    };
    Ok((status, Json(record)).into_response())
}

pub async fn get(
    State(state): State<AppState>,
    AuthUser(actor): AuthUser,
    Path(id): Path<String>,
) -> ApiResult<Json<Value>> {
    obs::load(&state, &actor, &id, true, false)
        .await?
        .map(Json)
        .ok_or_else(ApiError::not_found)
}

pub async fn put(
    State(state): State<AppState>,
    AuthUser(actor): AuthUser,
    Path(id): Path<String>,
    ApiJson(body): ApiJson<Value>,
) -> ApiResult<Json<Value>> {
    if body.get("id").and_then(Value::as_str) != Some(id.as_str()) {
        return Err(ApiError::invalid("id", "must equal the path id"));
    }
    if obs::load(&state, &actor, &id, false, true).await?.is_none() {
        return Err(ApiError::not_found());
    }
    let (_, outcome) = obs::write(&state, &actor, &body).await?;
    let record = current(&state, &actor, &id).await?;
    match outcome {
        Outcome::Applied => Ok(Json(record)),
        Outcome::Stale => Err(ApiError::stale(record)),
    }
}

pub async fn delete(
    State(state): State<AppState>,
    AuthUser(actor): AuthUser,
    Path(id): Path<String>,
) -> ApiResult<StatusCode> {
    obs::soft_delete(&state, &actor, &id).await?;
    Ok(StatusCode::NO_CONTENT)
}
