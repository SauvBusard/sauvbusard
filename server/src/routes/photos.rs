use super::media_common::{Target, check_parent, check_storage, count_for_parent, read_form};
use super::util::Params;
use crate::app::AppState;
use crate::auth::extract::AuthUser;
use crate::domain::store::photo_json;
use crate::domain::time;
use crate::error::{ApiError, ApiResult};
use crate::media::jpeg::{Role, sanitize_pair};
use crate::media::{
    PHOTO_MAX_BYTES, PHOTO_MAX_PER_NEST, PHOTO_MAX_PER_OBSERVATION, THUMB_MAX_BYTES,
};
use crate::photos::{full_key, thumb_key};
use crate::trash::{Kind, bump_parent, soft_delete_media};
use axum::Json;
use axum::extract::{Multipart, Path, Query, State};
use axum::http::{HeaderValue, StatusCode, header};
use axum::response::{IntoResponse, Response};
use sqlx::Row;

pub async fn upload(
    State(state): State<AppState>,
    AuthUser(actor): AuthUser,
    mp: Multipart,
) -> ApiResult<Response> {
    let form = read_form(mp, &[("file", PHOTO_MAX_BYTES), ("thumb", THUMB_MAX_BYTES)]).await?;
    let mut errors = Vec::new();
    let target = Target::parse(&form, &["file", "thumb"], &mut errors);
    let Some(target) = target.filter(|_| errors.is_empty()) else {
        return Err(ApiError::validation(errors));
    };
    let id = target.id.clone();

    let mut conn = state.pool.acquire().await?;
    check_parent(&mut conn, &actor, &target).await?;
    if let Some(row) = sqlx::query("SELECT * FROM photos WHERE id = ?")
        .bind(&id)
        .fetch_optional(&mut *conn)
        .await?
    {
        if !actor.is_author(row.get::<Option<String>, _>("author_id").as_deref()) {
            return Err(ApiError::forbidden("forbidden"));
        }
        return Ok((StatusCode::OK, Json(photo_json(&row))).into_response());
    }
    drop(conn);

    let (file, thumb) = (form.files["file"].clone(), form.files["thumb"].clone());
    let (full, small) =
        tokio::task::spawn_blocking(move || sanitize_pair(&file, &thumb, Role::Image))
            .await
            .map_err(ApiError::internal)??;

    let mut tx = state.pool.begin_with("BEGIN IMMEDIATE").await?;
    crate::history::begin_as(&mut tx, &actor, &state.clock.stamp()).await?;
    let max = if target.nest_id.is_some() {
        PHOTO_MAX_PER_NEST
    } else {
        PHOTO_MAX_PER_OBSERVATION
    };
    if count_for_parent(&mut tx, "photos", &target).await? >= max {
        return Err(ApiError::conflict("media_limit_reached"));
    }
    let used: i64 =
        sqlx::query_scalar("SELECT COALESCE(SUM(bytes), 0) FROM photos WHERE author_id = ?")
            .bind(&actor.id)
            .fetch_one(&mut *tx)
            .await?;
    if used as u64 + full.bytes.len() as u64 > state.config.photo_quota_bytes_per_user {
        return Err(ApiError::conflict("photo_quota_exceeded"));
    }
    check_storage(&mut tx, &state, full.bytes.len() as u64).await?;
    state
        .photos
        .put(&full_key(&id), full.bytes.clone().into())
        .await
        .map_err(ApiError::internal)?;
    state
        .photos
        .put(&thumb_key(&id), small.bytes.into())
        .await
        .map_err(ApiError::internal)?;
    sqlx::query("INSERT OR IGNORE INTO photos (id, observation_id, nest_id, author_id, width, height, bytes, created_at) VALUES (?, ?, ?, ?, ?, ?, ?, ?)")
        .bind(&id)
        .bind(&target.observation_id)
        .bind(&target.nest_id)
        .bind(&actor.id)
        .bind(i64::from(full.width))
        .bind(i64::from(full.height))
        .bind(full.bytes.len() as i64)
        .bind(time::now())
        .execute(&mut *tx)
        .await?;
    bump_parent(&mut tx, Kind::Photo, &id).await?;
    let row = sqlx::query("SELECT * FROM photos WHERE id = ?")
        .bind(&id)
        .fetch_one(&mut *tx)
        .await?;
    crate::history::commit(tx).await?;
    Ok((StatusCode::CREATED, Json(photo_json(&row))).into_response())
}

pub async fn get(
    State(state): State<AppState>,
    AuthUser(actor): AuthUser,
    Path(id): Path<String>,
    Query(p): Query<Params>,
) -> ApiResult<Response> {
    let thumb = match p.get("size").map(String::as_str) {
        None | Some("full") => false,
        Some("thumb") => true,
        Some(_) => return Err(ApiError::invalid("size", "must be thumb or full")),
    };
    let row = sqlx::query(
        "SELECT p.author_id, p.deleted_at, COALESCE(o.deleted_at, n.deleted_at) AS parent_deleted_at FROM photos p
         LEFT JOIN observations o ON o.id = p.observation_id LEFT JOIN nests n ON n.id = p.nest_id WHERE p.id = ?",
    )
    .bind(&id)
    .fetch_optional(&state.pool)
    .await?
    .ok_or_else(ApiError::not_found)?;
    let trashed = row.get::<Option<String>, _>("deleted_at").is_some()
        || row.get::<Option<String>, _>("parent_deleted_at").is_some();
    if trashed
        && !actor.manages_content()
        && !actor.is_author(row.get::<Option<String>, _>("author_id").as_deref())
    {
        return Err(ApiError::not_found());
    }
    let key = if thumb { thumb_key(&id) } else { full_key(&id) };
    let bytes = state
        .photos
        .get(&key)
        .await
        .map_err(ApiError::internal)?
        .ok_or_else(ApiError::not_found)?;
    let mut res = (StatusCode::OK, bytes).into_response();
    let h = res.headers_mut();
    h.insert(header::CONTENT_TYPE, HeaderValue::from_static("image/jpeg"));
    h.insert(
        header::CACHE_CONTROL,
        HeaderValue::from_static("private, max-age=31536000, immutable"),
    );
    Ok(res)
}

pub async fn delete(
    State(state): State<AppState>,
    AuthUser(actor): AuthUser,
    Path(id): Path<String>,
) -> ApiResult<StatusCode> {
    soft_delete_media(&state, &actor, Kind::Photo, &id).await?;
    Ok(StatusCode::NO_CONTENT)
}
