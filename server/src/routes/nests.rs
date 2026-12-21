use super::util::*;
use crate::app::AppState;
use crate::auth::extract::{ApiJson, AuthUser};
use crate::domain::actor::Actor;
use crate::domain::nests::{self as nests, Child, ListFilter};
use crate::domain::observations::Outcome;
use crate::domain::reference::NEST_STATUSES;
use crate::error::{ApiError, ApiResult, FieldError};
use axum::Json;
use axum::extract::{Path, Query, State};
use axum::http::StatusCode;
use axum::response::{IntoResponse, Response};
use serde::Deserialize;
use serde_json::Value;

pub async fn list(
    State(state): State<AppState>,
    AuthUser(actor): AuthUser,
    Query(p): Query<Params>,
) -> ApiResult<Json<Value>> {
    let codes: Vec<&str> = NEST_STATUSES.iter().map(|(c, _)| *c).collect();
    let filter = ListFilter {
        bbox: bbox(&p)?,
        species: species(&p)?,
        statuses: list_of(&p, "status", &codes)?,
        year: int(&p, "year")?,
        sector_id: p.get("sector_id").cloned(),
        mine: flag(&p, "mine")?,
        limit: limit(&p, 100, 500)?,
        cursor: pair_cursor(&p)?,
    };
    let (items, next) = nests::list(&state, &actor, filter).await?;
    Ok(Json(page(items, next)))
}

async fn current(state: &AppState, actor: &Actor, id: &str) -> ApiResult<Value> {
    nests::load_any(state, actor, id)
        .await?
        .ok_or_else(ApiError::not_found)
}

pub async fn create(
    State(state): State<AppState>,
    AuthUser(actor): AuthUser,
    ApiJson(body): ApiJson<Value>,
) -> ApiResult<Response> {
    let (id, outcome) = nests::write(&state, &actor, &body, None).await?;
    let status = if matches!(outcome, Outcome::Applied) {
        StatusCode::CREATED
    } else {
        StatusCode::OK
    };
    Ok((status, Json(current(&state, &actor, &id).await?)).into_response())
}

pub async fn get(
    State(state): State<AppState>,
    AuthUser(actor): AuthUser,
    Path(id): Path<String>,
) -> ApiResult<Json<Value>> {
    nests::load(&state, &actor, &id, true)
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
    current(&state, &actor, &id).await?;
    let (_, outcome) = nests::write(&state, &actor, &body, None).await?;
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
    nests::soft_delete(&state, &actor, &id).await?;
    Ok(StatusCode::NO_CONTENT)
}

#[derive(Deserialize)]
pub struct TransitionReq {
    to_status: String,
    note: Option<String>,
}

pub async fn transition(
    State(state): State<AppState>,
    AuthUser(actor): AuthUser,
    Path(id): Path<String>,
    ApiJson(req): ApiJson<TransitionReq>,
) -> ApiResult<Json<Value>> {
    let mut errors = Vec::new();
    if !NEST_STATUSES.iter().any(|(c, _)| *c == req.to_status) {
        errors.push(FieldError::new("to_status", "unknown status"));
    }
    if req.note.as_ref().is_some_and(|n| n.chars().count() > 256) {
        errors.push(FieldError::new("note", "at most 256 characters"));
    }
    if !errors.is_empty() {
        return Err(ApiError::validation(errors));
    }
    nests::transition(&state, &actor, &id, &req.to_status, req.note).await?;
    Ok(Json(current(&state, &actor, &id).await?))
}

async fn require_nest(state: &AppState, actor: &Actor, id: &str) -> ApiResult<bool> {
    let nest = nests::load(state, actor, id, false)
        .await?
        .ok_or_else(ApiError::not_found)?;
    Ok(nest["location_precision"] == "exact")
}

pub async fn list_visits(
    State(state): State<AppState>,
    AuthUser(actor): AuthUser,
    Path(id): Path<String>,
) -> ApiResult<Json<Value>> {
    let exact = require_nest(&state, &actor, &id).await?;
    let mut conn = state.pool.acquire().await?;
    Ok(Json(Value::Array(
        nests::visits_of(&mut conn, &id, exact).await?,
    )))
}

pub async fn list_chicks(
    State(state): State<AppState>,
    AuthUser(actor): AuthUser,
    Path(id): Path<String>,
) -> ApiResult<Json<Value>> {
    require_nest(&state, &actor, &id).await?;
    let mut conn = state.pool.acquire().await?;
    Ok(Json(Value::Array(nests::chicks_of(&mut conn, &id).await?)))
}

async fn child_create(
    state: AppState,
    actor: Actor,
    kind: Child,
    path_id: String,
    body: Value,
) -> ApiResult<Response> {
    if body.get("nest_id").and_then(Value::as_str) != Some(path_id.as_str()) {
        return Err(ApiError::invalid("nest_id", "must equal the path id"));
    }
    let (id, outcome) = nests::write_child(&state, &actor, kind, &body).await?;
    let record = nests::load_child(&state, &actor, kind, &id, true)
        .await?
        .ok_or_else(ApiError::not_found)?;
    let status = if matches!(outcome, Outcome::Applied) {
        StatusCode::CREATED
    } else {
        StatusCode::OK
    };
    Ok((status, Json(record)).into_response())
}

async fn child_put(
    state: AppState,
    actor: Actor,
    kind: Child,
    id: String,
    body: Value,
) -> ApiResult<Json<Value>> {
    if body.get("id").and_then(Value::as_str) != Some(id.as_str()) {
        return Err(ApiError::invalid("id", "must equal the path id"));
    }
    nests::load_child(&state, &actor, kind, &id, true)
        .await?
        .ok_or_else(ApiError::not_found)?;
    let (_, outcome) = nests::write_child(&state, &actor, kind, &body).await?;
    let record = nests::load_child(&state, &actor, kind, &id, true)
        .await?
        .ok_or_else(ApiError::not_found)?;
    match outcome {
        Outcome::Applied => Ok(Json(record)),
        Outcome::Stale => Err(ApiError::stale(record)),
    }
}

pub async fn create_visit(
    State(s): State<AppState>,
    AuthUser(a): AuthUser,
    Path(id): Path<String>,
    ApiJson(b): ApiJson<Value>,
) -> ApiResult<Response> {
    child_create(s, a, Child::Visit, id, b).await
}

pub async fn create_chick(
    State(s): State<AppState>,
    AuthUser(a): AuthUser,
    Path(id): Path<String>,
    ApiJson(b): ApiJson<Value>,
) -> ApiResult<Response> {
    child_create(s, a, Child::Chick, id, b).await
}

pub async fn put_visit(
    State(s): State<AppState>,
    AuthUser(a): AuthUser,
    Path(id): Path<String>,
    ApiJson(b): ApiJson<Value>,
) -> ApiResult<Json<Value>> {
    child_put(s, a, Child::Visit, id, b).await
}

pub async fn put_chick(
    State(s): State<AppState>,
    AuthUser(a): AuthUser,
    Path(id): Path<String>,
    ApiJson(b): ApiJson<Value>,
) -> ApiResult<Json<Value>> {
    child_put(s, a, Child::Chick, id, b).await
}

pub async fn delete_visit(
    State(s): State<AppState>,
    AuthUser(a): AuthUser,
    Path(id): Path<String>,
) -> ApiResult<StatusCode> {
    nests::soft_delete_child(&s, &a, Child::Visit, &id).await?;
    Ok(StatusCode::NO_CONTENT)
}

pub async fn delete_chick(
    State(s): State<AppState>,
    AuthUser(a): AuthUser,
    Path(id): Path<String>,
) -> ApiResult<StatusCode> {
    nests::soft_delete_child(&s, &a, Child::Chick, &id).await?;
    Ok(StatusCode::NO_CONTENT)
}
