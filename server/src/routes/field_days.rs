use super::util::*;
use crate::app::AppState;
use crate::auth::extract::{ApiJson, AuthUser};
use crate::domain::field_days::{self as days, Query as DayQuery};
use crate::domain::observations::Outcome;
use crate::domain::time;
use crate::error::{ApiError, ApiResult};
use axum::Json;
use axum::extract::{Path, Query, State};
use axum::http::{HeaderMap, StatusCode};
use axum::response::{IntoResponse, Response};
use chrono::NaiveDate;
use serde_json::Value;
use sqlx::Row;

pub fn query_of(p: &Params) -> ApiResult<DayQuery> {
    Ok(DayQuery {
        year: int(p, "year")?,
        sector_id: uuid_param(p, "sector_id")?,
        author_id: uuid_param(p, "author_id")?,
        mine: flag(p, "mine")?,
    })
}

pub async fn list(
    State(state): State<AppState>,
    AuthUser(actor): AuthUser,
    Query(p): Query<Params>,
) -> ApiResult<Json<Value>> {
    let q = query_of(&p)?;
    let mut conn = state.pool.acquire().await?;
    let rows = days::fetch(&mut conn, &actor, &q, false).await?;
    let items = rows.iter().map(days::view_json).collect();
    Ok(Json(days::page(items)))
}

pub async fn create(
    State(state): State<AppState>,
    AuthUser(actor): AuthUser,
    ApiJson(body): ApiJson<Value>,
) -> ApiResult<Response> {
    let (id, outcome) = days::write(&state, &actor, &body).await?;
    let status = if matches!(outcome, Outcome::Applied) {
        StatusCode::CREATED
    } else {
        StatusCode::OK
    };
    let record = days::view_for(&state, &actor, &id, true).await?;
    Ok((status, Json(record)).into_response())
}

pub async fn points(
    State(state): State<AppState>,
    AuthUser(actor): AuthUser,
    Query(p): Query<Params>,
) -> ApiResult<Json<Value>> {
    let day = p
        .get("day")
        .filter(|d| time::valid_date(d))
        .and_then(|d| NaiveDate::parse_from_str(d, "%Y-%m-%d").ok())
        .ok_or_else(|| ApiError::invalid("day", "must be a date YYYY-MM-DD"))?;
    let mut conn = state.pool.acquire().await?;
    let points = days::points_of(&mut conn, &actor.id, day).await?;
    Ok(Json(Value::Array(
        points.iter().map(days::point_json).collect(),
    )))
}

pub async fn get(
    State(state): State<AppState>,
    AuthUser(actor): AuthUser,
    Path(id): Path<String>,
) -> ApiResult<Response> {
    Ok(with_etag(days::view_for(&state, &actor, &id, false).await?))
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
    days::view_for(&state, &actor, &id, true).await?;
    let (_, outcome) = days::write_with(&state, &actor, &body, pre.as_ref()).await?;
    let record = days::view_for(&state, &actor, &id, true).await?;
    match outcome {
        Outcome::Applied => Ok(with_etag(record)),
        Outcome::Stale => {
            Err(stale_with_editor(&state, &actor, &pre, "field_days", &id, record).await?)
        }
    }
}

pub async fn delete(
    State(state): State<AppState>,
    AuthUser(actor): AuthUser,
    Path(id): Path<String>,
) -> ApiResult<StatusCode> {
    days::soft_delete(&state, &actor, &id).await?;
    Ok(StatusCode::NO_CONTENT)
}

pub async fn pulled(
    conn: &mut sqlx::SqliteConnection,
    author: &str,
    after: i64,
    limit: i64,
) -> Result<Vec<(i64, Value)>, sqlx::Error> {
    let rows = sqlx::query(sqlx::AssertSqlSafe(format!(
        "{} WHERE f.author_id = ? AND f.seq > ? ORDER BY f.seq LIMIT ?",
        days::SELECT
    )))
    .bind(author)
    .bind(after)
    .bind(limit)
    .fetch_all(conn)
    .await?;
    Ok(rows
        .iter()
        .map(|r| (r.get("seq"), days::view_json(r)))
        .collect())
}
