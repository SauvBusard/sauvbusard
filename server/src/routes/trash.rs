use super::util::*;
use crate::app::AppState;
use crate::auth::extract::{AuthUser, MeUser};
use crate::error::{ApiError, ApiResult};
use crate::trash::{self, Kind, ListFilter};
use axum::Json;
use axum::extract::{Path, Query, State};
use axum::http::StatusCode;
use serde_json::Value;

async fn page_of(
    state: &AppState,
    p: &Params,
    kind: Option<Kind>,
    author_id: Option<String>,
) -> ApiResult<Json<Value>> {
    let filter = ListFilter {
        kind,
        author_id,
        limit: limit(p, 100, 500)?,
        cursor: pair_cursor(p)?,
    };
    let mut conn = state.pool.acquire().await?;
    let (items, next) = trash::list(&mut conn, &filter).await?;
    Ok(Json(page(items, next)))
}

pub async fn my_trash(
    State(state): State<AppState>,
    MeUser(actor): MeUser,
    Query(p): Query<Params>,
) -> ApiResult<Json<Value>> {
    page_of(&state, &p, None, Some(actor.id)).await
}

pub async fn empty_my_trash(
    State(state): State<AppState>,
    MeUser(actor): MeUser,
) -> ApiResult<StatusCode> {
    trash::empty_mine(&state, &actor).await?;
    Ok(StatusCode::NO_CONTENT)
}

pub async fn restore(
    State(state): State<AppState>,
    AuthUser(actor): AuthUser,
    Path((kind, id)): Path<(String, String)>,
) -> ApiResult<StatusCode> {
    trash::restore(&state, &actor, trash::parse_kind(&kind)?, &id).await?;
    Ok(StatusCode::NO_CONTENT)
}

pub async fn purge(
    State(state): State<AppState>,
    AuthUser(actor): AuthUser,
    Path((kind, id)): Path<(String, String)>,
) -> ApiResult<StatusCode> {
    trash::purge_now(&state, &actor, trash::parse_kind(&kind)?, &id).await?;
    Ok(StatusCode::NO_CONTENT)
}

pub async fn admin_trash(
    State(state): State<AppState>,
    AuthUser(actor): AuthUser,
    Query(p): Query<Params>,
) -> ApiResult<Json<Value>> {
    actor.require_content_session()?;
    let kind = match p.get("type") {
        None => None,
        Some(t) => Some(
            Kind::parse(t).ok_or_else(|| ApiError::invalid("type", "unknown trash item type"))?,
        ),
    };
    page_of(&state, &p, kind, p.get("author_id").cloned()).await
}
