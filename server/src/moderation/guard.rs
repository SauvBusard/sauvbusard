use super::{Target, is_blocked, under_review};
use crate::app::AppState;
use crate::auth::extract::AuthUser;
use crate::domain::actor::Actor;
use crate::error::{ApiError, ApiResult};
use axum::extract::{Path, Request, State};
use axum::middleware::Next;
use axum::response::Response;
use sqlx::{Row, SqliteConnection};

pub async fn terms_accepted(
    conn: &mut SqliteConnection,
    user_id: &str,
    version: &str,
) -> Result<bool, sqlx::Error> {
    let n: i64 = sqlx::query_scalar(
        "SELECT COUNT(*) FROM terms_acceptances WHERE user_id = ? AND terms_version = ?",
    )
    .bind(user_id)
    .bind(version)
    .fetch_one(conn)
    .await?;
    Ok(n > 0)
}

pub async fn terms_gate(
    State(state): State<AppState>,
    AuthUser(actor): AuthUser,
    req: Request,
    next: Next,
) -> Result<Response, ApiError> {
    let mut conn = state.pool.acquire().await?;
    if !terms_accepted(&mut conn, &actor.id, &state.config.terms_version).await? {
        return Err(ApiError::forbidden("forbidden").detail("terms_required"));
    }
    drop(conn);
    Ok(next.run(req).await)
}

pub async fn media_visible(
    conn: &mut SqliteConnection,
    viewer: &Actor,
    target: Target,
    id: &str,
) -> ApiResult<bool> {
    let table = match target {
        Target::Photo => "photos",
        Target::Video => "videos",
        _ => return Ok(true),
    };
    let row = sqlx::query(sqlx::AssertSqlSafe(format!(
        "SELECT m.author_id, COALESCE(o.author_id, n.author_id) AS parent_author FROM {table} m
         LEFT JOIN observations o ON o.id = m.observation_id LEFT JOIN nests n ON n.id = m.nest_id WHERE m.id = ?"
    )))
    .bind(id)
    .fetch_optional(&mut *conn)
    .await?;
    let Some(row) = row else { return Ok(true) };
    let author: Option<String> = row.get("author_id");
    let parent: Option<String> = row.get("parent_author");
    if is_blocked(conn, &viewer.id, author.as_deref()).await?
        || is_blocked(conn, &viewer.id, parent.as_deref()).await?
    {
        return Ok(false);
    }
    if under_review(conn, target, id).await? {
        return Ok(viewer.is_admin() || viewer.is_author(author.as_deref()));
    }
    Ok(true)
}

async fn guard(
    state: &AppState,
    actor: &Actor,
    target: Target,
    id: &str,
    req: Request,
    next: Next,
) -> Result<Response, ApiError> {
    let mut conn = state.pool.acquire().await?;
    if !media_visible(&mut conn, actor, target, id).await? {
        return Err(ApiError::not_found());
    }
    drop(conn);
    Ok(next.run(req).await)
}

pub async fn guard_photo(
    State(state): State<AppState>,
    AuthUser(actor): AuthUser,
    Path(id): Path<String>,
    req: Request,
    next: Next,
) -> Result<Response, ApiError> {
    guard(&state, &actor, Target::Photo, &id, req, next).await
}

pub async fn guard_video(
    State(state): State<AppState>,
    AuthUser(actor): AuthUser,
    Path(id): Path<String>,
    req: Request,
    next: Next,
) -> Result<Response, ApiError> {
    guard(&state, &actor, Target::Video, &id, req, next).await
}
