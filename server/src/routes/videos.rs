use super::media_common::{Target, check_parent, check_storage, count_for_parent, read_form};
use super::util::Params;
use crate::app::AppState;
use crate::auth::extract::{AuthUser, MaybeAuth};
use crate::domain::actor::{Actor, load_actor};
use crate::domain::store::video_json;
use crate::error::{ApiError, ApiResult, FieldError};
use crate::media::jpeg::{Role, sanitize_pair};
use crate::media::upload::{erase_files, erase_upload, part_path};
use crate::media::{
    MediaError, POSTER_MAX_BYTES, THUMB_MAX_BYTES, VIDEO_CHUNK_BYTES, VIDEO_MAX_BYTES,
    VIDEO_MAX_PER_NEST, VIDEO_MAX_PER_OBSERVATION, mp4, poster_key, poster_thumb_key, video_key,
};
use crate::moderation::guard::media_visible;
use crate::moderation::{Target as ModTarget, under_review};
use crate::trash::{Kind, bump_parent, soft_delete_media};
use axum::Json;
use axum::body::Bytes;
use axum::extract::rejection::BytesRejection;
use axum::extract::{Multipart, Path, Query, State};
use axum::http::{HeaderMap, HeaderValue, StatusCode, header};
use axum::response::{IntoResponse, Response};
use sha2::{Digest, Sha256};
use sqlx::sqlite::SqliteRow;
use sqlx::{Row, SqliteConnection};
use tokio::io::{AsyncSeekExt, AsyncWriteExt};

async fn json_of(
    state: &AppState,
    actor: &Actor,
    row: &SqliteRow,
) -> ApiResult<Json<serde_json::Value>> {
    let mut v = video_json(row, actor, &state.signer);
    let mut conn = state.pool.acquire().await?;
    let review = under_review(&mut conn, ModTarget::Video, row.get::<&str, _>("id")).await?;
    v["under_review"] = review.into();
    Ok(Json(v))
}

async fn parent_trashed(conn: &mut SqliteConnection, row: &SqliteRow) -> Result<bool, sqlx::Error> {
    let n: i64 = sqlx::query_scalar(
        "SELECT (SELECT COUNT(*) FROM observations WHERE id = ?1 AND deleted_at IS NOT NULL) + (SELECT COUNT(*) FROM nests WHERE id = ?2 AND deleted_at IS NOT NULL)",
    )
    .bind(row.get::<Option<String>, _>("observation_id"))
    .bind(row.get::<Option<String>, _>("nest_id"))
    .fetch_one(conn)
    .await?;
    Ok(n > 0)
}

async fn visible(state: &AppState, actor: &Actor, id: &str) -> ApiResult<SqliteRow> {
    let mut conn = state.pool.acquire().await?;
    let row = sqlx::query("SELECT * FROM videos WHERE id = ?")
        .bind(id)
        .fetch_optional(&mut *conn)
        .await?
        .ok_or_else(ApiError::not_found)?;
    if actor.is_author(row.get::<Option<String>, _>("author_id").as_deref()) {
        return Ok(row);
    }
    let ready = row.get::<String, _>("status") == "ready";
    let trashed = row.get::<Option<String>, _>("deleted_at").is_some()
        || parent_trashed(&mut conn, &row).await?;
    if !ready || (trashed && !actor.manages_content()) {
        return Err(ApiError::not_found());
    }
    Ok(row)
}

pub async fn create(
    State(state): State<AppState>,
    AuthUser(actor): AuthUser,
    mp: Multipart,
) -> ApiResult<Response> {
    let form = read_form(
        mp,
        &[
            ("poster", POSTER_MAX_BYTES),
            ("poster_thumb", THUMB_MAX_BYTES),
        ],
    )
    .await?;
    let mut errors = Vec::new();
    let target = Target::parse(&form, &["poster", "poster_thumb"], &mut errors);
    let bytes = form
        .texts
        .get("bytes")
        .and_then(|b| b.parse::<u64>().ok())
        .filter(|b| *b >= 1);
    if bytes.is_none() {
        errors.push(FieldError::new("bytes", "must be a positive integer"));
    }
    let sha = form
        .texts
        .get("sha256")
        .filter(|s| s.len() == 64 && s.bytes().all(|c| matches!(c, b'0'..=b'9' | b'a'..=b'f')))
        .cloned();
    if sha.is_none() {
        errors.push(FieldError::new(
            "sha256",
            "must be 64 lowercase hex characters",
        ));
    }
    let (Some(target), Some(bytes), Some(sha)) = (target, bytes, sha) else {
        return Err(ApiError::validation(errors));
    };
    if !errors.is_empty() {
        return Err(ApiError::validation(errors));
    }
    let id = target.id.clone();

    let mut conn = state.pool.acquire().await?;
    check_parent(&mut conn, &actor, &target).await?;
    if let Some(row) = sqlx::query("SELECT * FROM videos WHERE id = ?")
        .bind(&id)
        .fetch_optional(&mut *conn)
        .await?
    {
        if !actor.is_author(row.get::<Option<String>, _>("author_id").as_deref()) {
            return Err(ApiError::forbidden("forbidden"));
        }
        return Ok((StatusCode::OK, json_of(&state, &actor, &row).await?).into_response());
    }
    drop(conn);
    if bytes > VIDEO_MAX_BYTES {
        return Err(MediaError::too_large("video file above 16 MiB").into());
    }

    let (poster, thumb) = (
        form.files["poster"].clone(),
        form.files["poster_thumb"].clone(),
    );
    let (poster, thumb) =
        tokio::task::spawn_blocking(move || sanitize_pair(&poster, &thumb, Role::Poster))
            .await
            .map_err(ApiError::internal)??;
    let poster_bytes = (poster.bytes.len() + thumb.bytes.len()) as u64;

    let mut tx = state.pool.begin_with("BEGIN IMMEDIATE").await?;
    let max = if target.nest_id.is_some() {
        VIDEO_MAX_PER_NEST
    } else {
        VIDEO_MAX_PER_OBSERVATION
    };
    if count_for_parent(&mut tx, "videos", &target).await? >= max {
        return Err(ApiError::conflict("media_limit_reached"));
    }
    let used: i64 = sqlx::query_scalar(
        "SELECT COALESCE(SUM(bytes + poster_bytes), 0) FROM videos WHERE author_id = ?",
    )
    .bind(&actor.id)
    .fetch_one(&mut *tx)
    .await?;
    if used as u64 + bytes + poster_bytes > state.config.video_quota_bytes_per_user {
        return Err(ApiError::conflict("video_quota_exceeded"));
    }
    check_storage(&mut tx, &state, bytes + poster_bytes).await?;
    let now = state.clock.stamp();
    sqlx::query("INSERT OR IGNORE INTO videos (id, observation_id, nest_id, author_id, status, bytes, received_bytes, sha256, poster_width, poster_height, poster_bytes, created_at, updated_at) VALUES (?, ?, ?, ?, 'uploading', ?, 0, ?, ?, ?, ?, ?, ?)")
        .bind(&id)
        .bind(&target.observation_id)
        .bind(&target.nest_id)
        .bind(&actor.id)
        .bind(bytes as i64)
        .bind(&sha)
        .bind(i64::from(poster.width))
        .bind(i64::from(poster.height))
        .bind(poster_bytes as i64)
        .bind(&now)
        .bind(&now)
        .execute(&mut *tx)
        .await?;
    let stored = state
        .photos
        .put(&poster_key(&id), poster.bytes.into())
        .await
        .and(
            state
                .photos
                .put(&poster_thumb_key(&id), thumb.bytes.into())
                .await,
        );
    if let Err(e) = stored {
        erase_files(&state, &id).await;
        return Err(ApiError::internal(e));
    }
    let row = sqlx::query("SELECT * FROM videos WHERE id = ?")
        .bind(&id)
        .fetch_one(&mut *tx)
        .await?;
    tx.commit().await?;
    Ok((StatusCode::CREATED, json_of(&state, &actor, &row).await?).into_response())
}

pub async fn get(
    State(state): State<AppState>,
    AuthUser(actor): AuthUser,
    Path(id): Path<String>,
) -> ApiResult<Response> {
    let row = visible(&state, &actor, &id).await?;
    Ok(json_of(&state, &actor, &row).await?.into_response())
}

pub async fn delete(
    State(state): State<AppState>,
    AuthUser(actor): AuthUser,
    Path(id): Path<String>,
) -> ApiResult<StatusCode> {
    let row = sqlx::query("SELECT author_id, status FROM videos WHERE id = ?")
        .bind(&id)
        .fetch_optional(&state.pool)
        .await?
        .ok_or_else(ApiError::not_found)?;
    if row.get::<String, _>("status") == "uploading" {
        let author: Option<String> = row.get("author_id");
        actor.guard_foreign_content(author.as_deref(), None)?;
        if !actor.is_author(author.as_deref()) && !actor.manages_content() {
            return Err(ApiError::forbidden("forbidden"));
        }
        erase_upload(&state, &id).await?;
        return Ok(StatusCode::NO_CONTENT);
    }
    soft_delete_media(&state, &actor, Kind::Video, &id).await?;
    Ok(StatusCode::NO_CONTENT)
}

fn parse_range_header(headers: &HeaderMap) -> ApiResult<(u64, u64, u64)> {
    let bad = || ApiError::invalid("Content-Range", "expected bytes <start>-<end>/<total>");
    let value = headers
        .get(header::CONTENT_RANGE)
        .and_then(|v| v.to_str().ok())
        .ok_or_else(bad)?;
    let rest = value.strip_prefix("bytes ").ok_or_else(bad)?;
    let (span, total) = rest.split_once('/').ok_or_else(bad)?;
    let (start, end) = span.split_once('-').ok_or_else(bad)?;
    let n = |s: &str| s.trim().parse::<u64>().map_err(|_| bad());
    let (start, end, total) = (n(start)?, n(end)?, n(total)?);
    if end < start || end - start >= VIDEO_CHUNK_BYTES as u64 {
        return Err(bad());
    }
    Ok((start, end, total))
}

pub async fn put_content(
    State(state): State<AppState>,
    AuthUser(actor): AuthUser,
    Path(id): Path<String>,
    headers: HeaderMap,
    body: Result<Bytes, BytesRejection>,
) -> ApiResult<Response> {
    let row = sqlx::query("SELECT * FROM videos WHERE id = ?")
        .bind(&id)
        .fetch_optional(&state.pool)
        .await?
        .ok_or_else(ApiError::not_found)?;
    if !actor.is_author(row.get::<Option<String>, _>("author_id").as_deref()) {
        return Err(
            if row.get::<String, _>("status") == "ready" || actor.manages_content() {
                ApiError::forbidden("forbidden")
            } else {
                ApiError::not_found()
            },
        );
    }
    if row.get::<Option<String>, _>("deleted_at").is_some() {
        return Err(ApiError::not_found());
    }
    let body = body.map_err(|_| MediaError::too_large("chunk above 1 MiB"))?;
    if body.len() > VIDEO_CHUNK_BYTES {
        return Err(MediaError::too_large("chunk above 1 MiB").into());
    }
    let (start, end, total) = parse_range_header(&headers)?;
    if body.len() as u64 != end - start + 1 {
        return Err(ApiError::invalid(
            "Content-Range",
            "range length differs from the body",
        ));
    }
    let declared = row.get::<i64, _>("bytes") as u64;
    let received = row.get::<i64, _>("received_bytes") as u64;
    if row.get::<String, _>("status") == "ready" {
        return Ok(json_of(&state, &actor, &row).await?.into_response());
    }
    if total != declared {
        return Err(ApiError::offset_mismatch(received));
    }
    if end >= total {
        return Err(ApiError::invalid(
            "Content-Range",
            "range beyond the declared size",
        ));
    }
    let fully_received = received == declared;
    if end < received && !(fully_received && end + 1 == declared) {
        return Ok(json_of(&state, &actor, &row).await?.into_response());
    }
    if received < declared && start != received {
        return Err(ApiError::offset_mismatch(received));
    }
    if received < declared {
        tokio::fs::create_dir_all(&state.config.media_upload_dir)
            .await
            .map_err(ApiError::internal)?;
        let mut file = tokio::fs::OpenOptions::new()
            .write(true)
            .create(true)
            .truncate(false)
            .open(part_path(&state, &id))
            .await
            .map_err(ApiError::internal)?;
        file.seek(std::io::SeekFrom::Start(start))
            .await
            .map_err(ApiError::internal)?;
        file.write_all(&body).await.map_err(ApiError::internal)?;
        file.flush().await.map_err(ApiError::internal)?;
        let moved = sqlx::query(
            "UPDATE videos SET received_bytes = ?, updated_at = ? WHERE id = ? AND status = 'uploading' AND received_bytes = ?",
        )
        .bind((end + 1) as i64)
        .bind(state.clock.stamp())
        .bind(&id)
        .bind(start as i64)
        .execute(&state.pool)
        .await?
        .rows_affected();
        if moved == 0 {
            let now: i64 = sqlx::query_scalar("SELECT received_bytes FROM videos WHERE id = ?")
                .bind(&id)
                .fetch_optional(&state.pool)
                .await?
                .unwrap_or(0);
            return Err(ApiError::offset_mismatch(now as u64));
        }
    }
    if end + 1 < declared {
        let row = sqlx::query("SELECT * FROM videos WHERE id = ?")
            .bind(&id)
            .fetch_one(&state.pool)
            .await?;
        return Ok(json_of(&state, &actor, &row).await?.into_response());
    }
    finalize(&state, &actor, &id, declared).await
}

async fn finalize(state: &AppState, actor: &Actor, id: &str, declared: u64) -> ApiResult<Response> {
    let gate = state.finalize_gate(id);
    let result = {
        let _turn = gate.lock().await;
        finalize_once(state, actor, id, declared).await
    };
    state.release_finalize_gate(id, gate);
    result
}

async fn finalize_once(
    state: &AppState,
    actor: &Actor,
    id: &str,
    declared: u64,
) -> ApiResult<Response> {
    let current = sqlx::query("SELECT * FROM videos WHERE id = ?")
        .bind(id)
        .fetch_optional(&state.pool)
        .await?
        .ok_or_else(ApiError::not_found)?;
    if current.get::<Option<String>, _>("deleted_at").is_some() {
        return Err(ApiError::not_found());
    }
    if current.get::<String, _>("status") == "ready" {
        return Ok(json_of(state, actor, &current).await?.into_response());
    }
    let raw = tokio::fs::read(part_path(state, id))
        .await
        .map_err(ApiError::internal)?;
    if raw.len() as u64 != declared {
        let _ = tokio::fs::remove_file(part_path(state, id)).await;
        sqlx::query("UPDATE videos SET received_bytes = 0, updated_at = ? WHERE id = ? AND status = 'uploading'")
            .bind(state.clock.stamp())
            .bind(id)
            .execute(&state.pool)
            .await?;
        return Err(ApiError::offset_mismatch(0));
    }
    let expected: String = sqlx::query_scalar("SELECT sha256 FROM videos WHERE id = ?")
        .bind(id)
        .fetch_one(&state.pool)
        .await?;
    let _permit = state
        .video_slots
        .acquire()
        .await
        .map_err(ApiError::internal)?;
    let outcome = tokio::task::spawn_blocking(move || {
        let digest = Sha256::digest(&raw);
        let hex: String = digest.iter().map(|b| format!("{b:02x}")).collect();
        if hex != expected {
            return Err(MediaError::unprocessable(
                "upload_checksum_mismatch",
                "the SHA-256 of the received file differs from the announced one",
            ));
        }
        mp4::process(&raw)
    })
    .await
    .map_err(ApiError::internal)?;
    let rewritten = match outcome {
        Ok(r) => r,
        Err(e) => {
            erase_upload(state, id).await?;
            return Err(e.into());
        }
    };
    let size = rewritten.bytes.len() as i64;
    state
        .photos
        .put(&video_key(id), rewritten.bytes.into())
        .await
        .map_err(ApiError::internal)?;
    let info = rewritten.info;
    let now = state.clock.stamp();
    let mut tx = state.pool.begin_with("BEGIN IMMEDIATE").await?;
    crate::history::begin_as(&mut tx, actor, &now).await?;
    let done = sqlx::query("UPDATE videos SET status = 'ready', bytes = ?1, received_bytes = ?1, width = ?2, height = ?3, rotation = ?4, duration_ms = ?5, frame_rate = ?6, codec = ?7, ready_at = ?8, updated_at = ?8 WHERE id = ?9 AND status = 'uploading'")
        .bind(size)
        .bind(i64::from(info.width))
        .bind(i64::from(info.height))
        .bind(i64::from(info.rotation))
        .bind(info.duration_ms as i64)
        .bind(info.frame_rate)
        .bind(&info.codec)
        .bind(&now)
        .bind(id)
        .execute(&mut *tx)
        .await?
        .rows_affected();
    if done > 0 {
        bump_parent(&mut tx, Kind::Video, id).await?;
    }
    let row = sqlx::query("SELECT * FROM videos WHERE id = ?")
        .bind(id)
        .fetch_one(&mut *tx)
        .await?;
    crate::history::commit(tx).await?;
    let _ = tokio::fs::remove_file(part_path(state, id)).await;
    Ok(json_of(state, actor, &row).await?.into_response())
}

fn byte_range(spec: &str, size: u64) -> Option<(u64, u64)> {
    let (a, b) = spec.split_once('-')?;
    if size == 0 {
        return None;
    }
    if a.is_empty() {
        let n: u64 = b.parse().ok()?;
        return (n > 0).then(|| (size.saturating_sub(n), size - 1));
    }
    let start: u64 = a.parse().ok()?;
    let end = if b.is_empty() {
        size - 1
    } else {
        b.parse::<u64>().ok()?.min(size - 1)
    };
    (start <= end && start < size).then_some((start, end))
}

pub async fn stream(
    State(state): State<AppState>,
    MaybeAuth(bearer): MaybeAuth,
    Path(id): Path<String>,
    Query(q): Query<Params>,
    headers: HeaderMap,
) -> ApiResult<Response> {
    let actor = if let Some(sig) = q.get("sig") {
        let exp = q.get("exp").and_then(|e| e.parse::<i64>().ok());
        let user = q.get("u");
        let (Some(exp), Some(user)) = (exp, user) else {
            return Err(ApiError::unauthorized("unauthorized"));
        };
        if !state.signer.verify(&id, user, exp, sig) {
            return Err(ApiError::unauthorized("unauthorized"));
        }
        let mut conn = state.pool.acquire().await?;
        let active: Option<(String, Option<String>)> =
            sqlx::query_as("SELECT status, deletion_due_at FROM users WHERE id = ?")
                .bind(user)
                .fetch_optional(&mut *conn)
                .await?;
        match active {
            Some((status, None)) if status == "active" => {}
            _ => return Err(ApiError::unauthorized("unauthorized")),
        }
        load_actor(&mut conn, user)
            .await?
            .ok_or_else(|| ApiError::unauthorized("unauthorized"))?
    } else {
        bearer.ok_or_else(|| ApiError::unauthorized("unauthorized"))?
    };
    let mut conn = state.pool.acquire().await?;
    if !media_visible(&mut conn, &actor, ModTarget::Video, &id).await? {
        return Err(ApiError::not_found());
    }
    drop(conn);
    let row = visible(&state, &actor, &id).await?;
    if row.get::<String, _>("status") != "ready" {
        return Err(ApiError::not_found());
    }
    let key = video_key(&id);
    let size = state
        .photos
        .size(&key)
        .await
        .map_err(ApiError::internal)?
        .ok_or_else(ApiError::not_found)?;
    let range = headers
        .get(header::RANGE)
        .and_then(|v| v.to_str().ok())
        .and_then(|v| v.strip_prefix("bytes="))
        .filter(|v| !v.contains(','));
    let mut res = match range {
        None => {
            let body = state
                .photos
                .get_range(&key, 0, size)
                .await
                .map_err(ApiError::internal)?;
            (StatusCode::OK, body).into_response()
        }
        Some(spec) => match byte_range(spec, size) {
            None => {
                let mut r = StatusCode::RANGE_NOT_SATISFIABLE.into_response();
                r.headers_mut().insert(
                    header::CONTENT_RANGE,
                    HeaderValue::from_str(&format!("bytes */{size}"))
                        .map_err(ApiError::internal)?,
                );
                r.headers_mut()
                    .insert(header::ACCEPT_RANGES, HeaderValue::from_static("bytes"));
                return Ok(r);
            }
            Some((start, end)) => {
                let body = state
                    .photos
                    .get_range(&key, start, end + 1)
                    .await
                    .map_err(ApiError::internal)?;
                let mut r = (StatusCode::PARTIAL_CONTENT, body).into_response();
                r.headers_mut().insert(
                    header::CONTENT_RANGE,
                    HeaderValue::from_str(&format!("bytes {start}-{end}/{size}"))
                        .map_err(ApiError::internal)?,
                );
                r
            }
        },
    };
    let h = res.headers_mut();
    h.insert(header::CONTENT_TYPE, HeaderValue::from_static("video/mp4"));
    h.insert(header::ACCEPT_RANGES, HeaderValue::from_static("bytes"));
    h.insert(
        header::CACHE_CONTROL,
        HeaderValue::from_static("private, max-age=3600"),
    );
    h.insert(
        header::REFERRER_POLICY,
        HeaderValue::from_static("no-referrer"),
    );
    Ok(res)
}

pub async fn poster(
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
    visible(&state, &actor, &id).await?;
    let key = if thumb {
        poster_thumb_key(&id)
    } else {
        poster_key(&id)
    };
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

#[cfg(test)]
mod tests {
    use super::*;

    fn range(v: &str) -> ApiResult<(u64, u64, u64)> {
        let mut h = HeaderMap::new();
        h.insert(header::CONTENT_RANGE, v.parse().unwrap());
        parse_range_header(&h)
    }

    #[test]
    fn range_spans_are_bounded_by_the_chunk_size() {
        assert!(range("bytes 0-18446744073709551615/18446744073709551615").is_err());
        assert!(range(&format!("bytes 0-{}/9999999", VIDEO_CHUNK_BYTES)).is_err());
        assert_eq!(
            range(&format!("bytes 0-{}/9999999", VIDEO_CHUNK_BYTES - 1)).ok(),
            Some((0, VIDEO_CHUNK_BYTES as u64 - 1, 9_999_999))
        );
    }
}
