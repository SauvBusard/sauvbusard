use super::util::*;
use crate::app::AppState;
use crate::auth::extract::{ApiJson, AuthUser};
use crate::domain::listing::{
    self, OBS_SORTS, ObsFilter, ObsQuery, Window, parse_sort, read_cursor,
};
use crate::domain::observations::{self as obs, Outcome};
use crate::domain::reference::{SEXES, TAG_STATUSES};
use crate::error::{ApiError, ApiResult};
use axum::Json;
use axum::extract::{Path, Query, State};
use axum::http::{HeaderMap, StatusCode};
use axum::response::{IntoResponse, Response};
use serde_json::Value;

pub async fn list(
    State(state): State<AppState>,
    AuthUser(actor): AuthUser,
    Query(p): Query<Params>,
) -> ApiResult<Json<Value>> {
    let summary = view_of(&p)?;
    let sort = parse_sort(p.get("sort").map(String::as_str), OBS_SORTS, "-observed_at")?;
    let filter = ObsFilter {
        bbox: bbox(&p)?,
        species: species(&p)?,
        from: time_bound(&p, "from", false)?,
        to: time_bound(&p, "to", true)?,
        breeding_min: int(&p, "breeding_min")?,
        breeding_max: int(&p, "breeding_max")?,
        author_id: uuid_param(&p, "author_id")?,
        mine: flag(&p, "mine")?,
        sector_id: uuid_param(&p, "sector_id")?,
        year: int(&p, "year")?,
        region: text(&p, "region", 1, 8)?,
        departement: text(&p, "departement", 1, 4)?,
        sexes: list_of(&p, "sex", &codes(SEXES))?,
        tag_statuses: list_of(&p, "tag_status", &codes(TAG_STATUSES))?,
        tag: text(&p, "tag", 1, 32)?,
        has_media: p
            .contains_key("has_media")
            .then(|| flag(&p, "has_media"))
            .transpose()?,
        nest_id: uuid_param(&p, "nest_id")?,
        territory: territory_filter(&state, &p).await?,
    };
    let window = Window {
        sort,
        cursor: read_cursor(p.get("cursor"), sort.col)?,
        limit: list_limit(&p, summary)?,
        include_total: flag(&p, "include_total")?,
    };
    let query = ObsQuery {
        filter,
        window,
        summary,
    };
    Ok(Json(
        listing::list_observations(&state, &actor, query).await?,
    ))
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
) -> ApiResult<Response> {
    obs::load(&state, &actor, &id, true, false)
        .await?
        .map(with_etag)
        .ok_or_else(ApiError::not_found)
}

pub async fn put(
    State(state): State<AppState>,
    AuthUser(actor): AuthUser,
    Path(id): Path<String>,
    headers: HeaderMap,
    ApiJson(body): ApiJson<Value>,
) -> ApiResult<Response> {
    let pre = if_match(&headers)?;
    if body.get("id").and_then(Value::as_str) != Some(id.as_str()) {
        return Err(ApiError::invalid("id", "must equal the path id"));
    }
    if obs::load(&state, &actor, &id, false, true).await?.is_none() {
        return Err(ApiError::not_found());
    }
    let (_, outcome) = obs::write_with(&state, &actor, &body, pre.as_ref()).await?;
    let record = current(&state, &actor, &id).await?;
    match outcome {
        Outcome::Applied => Ok(with_etag(record)),
        Outcome::Stale => {
            Err(stale_with_editor(&state, &actor, &pre, "observations", &id, record).await?)
        }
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
