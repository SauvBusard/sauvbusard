use super::util::Params;
use crate::app::AppState;
use crate::auth::extract::AuthUser;
use crate::domain::spec::valid_id;
use crate::domain::store::photo_json;
use crate::domain::time;
use crate::error::{ApiError, ApiResult, FieldError};
use crate::photos::{full_key, process_image, thumb_key};
use crate::trash::{Kind, bump_parent, soft_delete_media};
use axum::Json;
use axum::extract::{Multipart, Path, Query, State};
use axum::http::{HeaderValue, StatusCode, header};
use axum::response::{IntoResponse, Response};
use sqlx::Row;

const MAX_BYTES: usize = 15 * 1024 * 1024;

pub async fn upload(
    State(state): State<AppState>,
    AuthUser(actor): AuthUser,
    mut mp: Multipart,
) -> ApiResult<Response> {
    let (mut id, mut obs, mut nest, mut file) = (
        None::<String>,
        None::<String>,
        None::<String>,
        None::<Vec<u8>>,
    );
    while let Some(field) = mp.next_field().await.map_err(|_| ApiError::too_large())? {
        let name = field.name().unwrap_or_default().to_string();
        match name.as_str() {
            "id" | "observation_id" | "nest_id" => {
                let text = field
                    .text()
                    .await
                    .map_err(|_| ApiError::invalid(&name, "unreadable"))?;
                match name.as_str() {
                    "id" => id = Some(text),
                    "observation_id" => obs = Some(text),
                    _ => nest = Some(text),
                }
            }
            "file" => {
                let bytes = field.bytes().await.map_err(|_| ApiError::too_large())?;
                if bytes.len() > MAX_BYTES {
                    return Err(ApiError::too_large());
                }
                file = Some(bytes.to_vec());
            }
            _ => {}
        }
    }
    let mut errors = Vec::new();
    let id = id.filter(|i| valid_id(i));
    if id.is_none() {
        errors.push(FieldError::new("id", "must be a lowercase UUID"));
    }
    let obs = obs.filter(|s| !s.is_empty());
    let nest = nest.filter(|s| !s.is_empty());
    if obs.is_some() == nest.is_some() {
        errors.push(FieldError::new(
            "observation_id",
            "exactly one of observation_id and nest_id is required",
        ));
    }
    if file.is_none() {
        errors.push(FieldError::new("file", "required"));
    }
    if !errors.is_empty() {
        return Err(ApiError::validation(errors));
    }
    let (id, file) = (id.unwrap_or_default(), file.unwrap_or_default());

    let mut conn = state.pool.acquire().await?;
    let (table, parent_id) = match (&obs, &nest) {
        (Some(o), _) => ("observations", o.clone()),
        (_, Some(n)) => ("nests", n.clone()),
        _ => unreachable!(),
    };
    let sector_col = if table == "nests" {
        "sector_id"
    } else {
        "NULL"
    };
    let parent = sqlx::query(sqlx::AssertSqlSafe(format!(
        "SELECT author_id, {sector_col} AS sector_id, deleted_at FROM {table} WHERE id = ?"
    )))
    .bind(&parent_id)
    .fetch_optional(&mut *conn)
    .await?;
    let Some(parent) = parent else {
        return Err(ApiError::not_found());
    };
    if parent.get::<Option<String>, _>("deleted_at").is_some() {
        return Err(ApiError::not_found());
    }
    let p_author: Option<String> = parent.get("author_id");
    let allowed = if table == "nests" {
        actor.can_edit(
            p_author.as_deref(),
            parent.get::<Option<String>, _>("sector_id").as_deref(),
        )
    } else {
        actor.is_author(p_author.as_deref())
    };
    if !allowed {
        return Err(ApiError::forbidden("forbidden"));
    }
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
    let processed = tokio::task::spawn_blocking(move || process_image(&file))
        .await
        .map_err(ApiError::internal)?
        .map_err(|e| ApiError::invalid("file", &e))?;
    state
        .photos
        .put(&full_key(&id), processed.full.clone().into())
        .await
        .map_err(ApiError::internal)?;
    state
        .photos
        .put(&thumb_key(&id), processed.thumb.clone().into())
        .await
        .map_err(ApiError::internal)?;
    let mut tx = state.pool.begin_with("BEGIN IMMEDIATE").await?;
    sqlx::query("INSERT OR IGNORE INTO photos (id, observation_id, nest_id, author_id, width, height, bytes, created_at) VALUES (?, ?, ?, ?, ?, ?, ?, ?)")
        .bind(&id)
        .bind(&obs)
        .bind(&nest)
        .bind(&actor.id)
        .bind(i64::from(processed.width))
        .bind(i64::from(processed.height))
        .bind(processed.full.len() as i64)
        .bind(time::now())
        .execute(&mut *tx)
        .await?;
    bump_parent(&mut tx, Kind::Photo, &id).await?;
    let row = sqlx::query("SELECT * FROM photos WHERE id = ?")
        .bind(&id)
        .fetch_one(&mut *tx)
        .await?;
    tx.commit().await?;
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
        && !actor.is_admin()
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
