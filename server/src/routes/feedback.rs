use crate::app::AppState;
use crate::auth::extract::{ApiJson, AuthUser, MeUser};
use crate::domain::spec::valid_id;
use crate::domain::time;
use crate::error::{ApiError, ApiResult, FieldError};
use crate::feedback::github::Github;
use crate::feedback::sanitize::sanitize_text;
use crate::feedback::{self, Category, MediaKind, PublishedMedia};
use crate::media::jpeg::{Role, sanitize};
use crate::media::{MediaError, PHOTO_MAX_BYTES, VIDEO_MAX_BYTES, mp4};
use crate::photos::feedback_media_key;
use axum::Json;
use axum::extract::{Multipart, Path, State};
use axum::http::{HeaderValue, StatusCode, header};
use axum::response::{IntoResponse, Response};
use chrono::Duration;
use serde_json::{Map, Value, json};
use sqlx::Row;

const TEXT_MAX_BYTES: usize = 64 * 1024;
const PREVIEWS_PER_HOUR: u32 = 120;

fn unavailable() -> ApiError {
    ApiError::code(StatusCode::SERVICE_UNAVAILABLE, "feedback_unavailable")
}

fn github(state: &AppState) -> ApiResult<Github<'_>> {
    match state.config.feedback_github_token.as_deref() {
        Some(token) if state.config.feedback_enabled() && state.keys.is_some() => Ok(Github {
            api: &state.config.feedback_github_api,
            repo: &state.config.feedback_github_repo,
            token,
        }),
        _ => Err(unavailable()),
    }
}

fn upstream(e: String) -> ApiError {
    tracing::warn!(error = %e, "feedback github call failed");
    unavailable()
}

struct Incoming {
    texts: Map<String, Value>,
    screenshot: Option<bytes::Bytes>,
    media: Vec<bytes::Bytes>,
}

async fn read(mut mp: Multipart) -> ApiResult<Incoming> {
    let mut form = Incoming {
        texts: Map::new(),
        screenshot: None,
        media: Vec::new(),
    };
    while let Some(field) = mp.next_field().await.map_err(|_| ApiError::too_large())? {
        let name = field.name().unwrap_or_default().to_string();
        if name == "media" || name == "screenshot" {
            if name == "media" && form.media.len() >= feedback::PHOTOS_MAX + feedback::VIDEOS_MAX {
                return Err(ApiError::invalid("media", "too_many"));
            }
            let bytes = field.bytes().await.map_err(|_| ApiError::too_large())?;
            if bytes.len() as u64 > VIDEO_MAX_BYTES {
                return Err(MediaError::too_large("media is too large").into());
            }
            if name == "screenshot" {
                if form.screenshot.is_some() {
                    return Err(ApiError::invalid("screenshot", "too_many"));
                }
                form.screenshot = Some(bytes);
            } else {
                form.media.push(bytes);
            }
            continue;
        }
        let max = if name == "logs" {
            feedback::LOGS_MAX_BYTES
        } else {
            TEXT_MAX_BYTES
        };
        let bytes = field.bytes().await.map_err(|_| ApiError::too_large())?;
        if bytes.len() > max {
            return Err(ApiError::invalid(&name, "too_long"));
        }
        let text = String::from_utf8(bytes.to_vec())
            .map_err(|_| ApiError::invalid(&name, "unreadable"))?;
        let value = if name == "context" {
            serde_json::from_str(&text).unwrap_or(Value::String(text))
        } else {
            Value::String(text)
        };
        form.texts.insert(name, value);
    }
    Ok(form)
}

struct Draft {
    id: Option<String>,
    surface: String,
    category: Category,
    description: String,
    steps: Option<String>,
    context: Value,
    logs: Option<String>,
}

fn text(fields: &Map<String, Value>, name: &str) -> Option<String> {
    fields
        .get(name)
        .and_then(Value::as_str)
        .map(str::trim)
        .filter(|s| !s.is_empty())
        .map(str::to_string)
}

fn validate(fields: &Map<String, Value>, needs_id: bool) -> ApiResult<Draft> {
    let mut errors = Vec::new();
    let id = text(fields, "id");
    if needs_id && !id.as_deref().is_some_and(valid_id) {
        errors.push(FieldError::new("id", "invalid"));
    }
    let surface = text(fields, "surface").unwrap_or_default();
    if !matches!(surface.as_str(), "app" | "site") {
        errors.push(FieldError::new("surface", "invalid"));
    }
    let category = Category::parse(&text(fields, "category").unwrap_or_default());
    if category.is_none() {
        errors.push(FieldError::new("category", "invalid"));
    }
    let description = text(fields, "description").unwrap_or_default();
    if description.is_empty() {
        errors.push(FieldError::new("description", "required"));
    } else if description.chars().count() > feedback::DESCRIPTION_MAX_CHARS {
        errors.push(FieldError::new("description", "too_long"));
    }
    let steps = text(fields, "steps");
    if steps
        .as_ref()
        .is_some_and(|s| s.chars().count() > feedback::STEPS_MAX_CHARS)
    {
        errors.push(FieldError::new("steps", "too_long"));
    }
    let context = match fields.get("context") {
        Some(v @ Value::Object(_)) if v.to_string().len() <= feedback::CONTEXT_MAX_BYTES => {
            v.clone()
        }
        Some(Value::Object(_)) => {
            errors.push(FieldError::new("context", "too_long"));
            Value::Null
        }
        Some(_) => {
            errors.push(FieldError::new("context", "invalid"));
            Value::Null
        }
        None => {
            errors.push(FieldError::new("context", "required"));
            Value::Null
        }
    };
    let logs = text(fields, "logs");
    if logs
        .as_ref()
        .is_some_and(|l| l.len() > feedback::LOGS_MAX_BYTES)
    {
        errors.push(FieldError::new("logs", "too_long"));
    }
    if !errors.is_empty() {
        return Err(ApiError::validation(errors));
    }
    Ok(Draft {
        id,
        surface,
        category: category.expect("validated"),
        description,
        steps,
        context,
        logs,
    })
}

async fn known_names(state: &AppState, own: &str) -> ApiResult<Vec<String>> {
    let rows: Vec<(String, Option<String>)> =
        sqlx::query_as("SELECT pseudonym, display_name FROM users")
            .fetch_all(&state.pool)
            .await?;
    let mut names = vec![own.to_string()];
    for (pseudonym, display) in rows {
        names.push(pseudonym);
        names.extend(display);
    }
    Ok(names)
}

struct Rendered {
    title: String,
    main: String,
    labels: Vec<String>,
}

async fn render(
    state: &AppState,
    actor_id: &str,
    pseudonym: &str,
    d: &Draft,
) -> ApiResult<Rendered> {
    let keys = state.keys.clone().ok_or_else(unavailable)?;
    let owned = known_names(state, pseudonym).await?;
    let names: Vec<&str> = owned.iter().map(String::as_str).collect();
    let description = sanitize_text(&d.description, &names);
    let steps = d.steps.as_deref().map(|s| sanitize_text(s, &names));
    let context = feedback::clean_context(&d.context, &names);
    let logs = d.logs.as_deref().map(|l| feedback::clean_logs(l, &names));
    let reporter = keys.hash_code("feedback-reporter", actor_id)[..12].to_string();
    let main = feedback::body(&feedback::Report {
        surface: &d.surface,
        category: d.category,
        description: &description,
        steps: steps.as_deref(),
        context: &context,
        logs: logs.as_deref(),
        reporter: &reporter,
    });
    Ok(Rendered {
        title: feedback::title(&d.surface, d.category, &description),
        main,
        labels: feedback::labels(d.category, &d.surface),
    })
}

async fn existing(state: &AppState, id: &str, account: &str) -> ApiResult<Option<(i64, String)>> {
    let row = sqlx::query(
        "SELECT account_id, issue_number, issue_url FROM feedback_reports WHERE id = ?",
    )
    .bind(id)
    .fetch_optional(&state.pool)
    .await?;
    match row {
        None => Ok(None),
        Some(r) if r.get::<String, _>("account_id") == account => {
            Ok(Some((r.get("issue_number"), r.get("issue_url"))))
        }
        Some(_) => Err(ApiError::invalid("id", "taken")),
    }
}

async fn check_rate(state: &AppState, account: &str) -> ApiResult<()> {
    let now = state.clock.now();
    for (window, limit) in [
        (Duration::hours(1), feedback::PER_HOUR),
        (Duration::days(1), feedback::PER_DAY),
    ] {
        let rows: Vec<String> = sqlx::query_scalar(
            "SELECT created_at FROM feedback_reports WHERE account_id = ? AND created_at > ? ORDER BY created_at",
        )
        .bind(account)
        .bind(time::fmt(now - window))
        .fetch_all(&state.pool)
        .await?;
        if rows.len() as i64 >= limit {
            let wait = rows
                .first()
                .and_then(|t| chrono::DateTime::parse_from_rfc3339(t).ok())
                .map(|t| {
                    (t.with_timezone(&chrono::Utc) + window - now)
                        .num_seconds()
                        .max(0) as u64
                        + 1
                })
                .unwrap_or(60);
            return Err(ApiError::rate_limited(wait));
        }
    }
    Ok(())
}

async fn clean_photo(bytes: bytes::Bytes) -> ApiResult<Vec<u8>> {
    if bytes.len() > PHOTO_MAX_BYTES {
        return Err(MediaError::too_large(format!("at most {PHOTO_MAX_BYTES} bytes")).into());
    }
    if !bytes.starts_with(&[0xFF, 0xD8]) {
        return Err(MediaError::unsupported("the screenshot must be a JPEG").into());
    }
    let clean = tokio::task::spawn_blocking(move || sanitize(&bytes, Role::Image))
        .await
        .map_err(ApiError::internal)??;
    Ok(clean.bytes)
}

async fn clean_media(raw: Vec<bytes::Bytes>) -> ApiResult<Vec<(MediaKind, Vec<u8>)>> {
    let mut out = Vec::new();
    let (mut photos, mut videos) = (0, 0);
    for bytes in raw {
        let item = if bytes.starts_with(&[0xFF, 0xD8]) {
            photos += 1;
            (MediaKind::Photo, clean_photo(bytes).await?)
        } else if bytes.get(4..8) == Some(b"ftyp") {
            videos += 1;
            let clean = tokio::task::spawn_blocking(move || mp4::process(&bytes))
                .await
                .map_err(ApiError::internal)??;
            (MediaKind::Video, clean.bytes)
        } else {
            return Err(
                MediaError::unsupported("media must be a JPEG photo or an MP4 video").into(),
            );
        };
        if photos > feedback::PHOTOS_MAX || videos > feedback::VIDEOS_MAX {
            return Err(ApiError::invalid("media", "too_many"));
        }
        out.push(item);
    }
    Ok(out)
}

fn media_path(created_at: &str, feedback_id: &str, position: i64, kind: MediaKind) -> String {
    let month = created_at.get(..7).unwrap_or("0000-00").replace('-', "/");
    format!("{month}/{feedback_id}/{position}.{}", kind.ext())
}

fn created(reference: i64, url: &str) -> Response {
    (
        StatusCode::CREATED,
        Json(json!({ "reference": reference, "url": url })),
    )
        .into_response()
}

pub async fn create(
    State(state): State<AppState>,
    MeUser(actor): MeUser,
    mp: Multipart,
) -> ApiResult<Response> {
    let gh = github(&state)?;
    let mut form = read(mp).await?;
    let draft = validate(&form.texts, true)?;
    let id = draft.id.clone().expect("validated");
    if let Some((reference, url)) = existing(&state, &id, &actor.id).await? {
        return Ok(created(reference, &url));
    }
    check_rate(&state, &actor.id).await?;
    if form.screenshot.is_some() && draft.surface != "app" {
        return Err(ApiError::invalid("screenshot", "app_only"));
    }
    let screenshot = match form.screenshot.take() {
        Some(b) => Some(clean_photo(b).await?),
        None => None,
    };
    let mut media = clean_media(std::mem::take(&mut form.media)).await?;
    let rendered = render(&state, &actor.id, &actor.pseudonym, &draft).await?;
    let now = state.clock.stamp();

    let mut published = Vec::new();
    if let Some(bytes) = &screenshot {
        let path = media_path(&now, &id, 1, MediaKind::Screenshot);
        let url = gh
            .publish_file(&path, bytes, &format!("Retour {id} : capture masquée"))
            .await
            .map_err(upstream)?;
        published.push(PublishedMedia {
            kind: MediaKind::Screenshot,
            url,
        });
    }
    let mut stored: Vec<(String, MediaKind, String, usize)> = Vec::new();
    for (kind, bytes) in media.drain(..) {
        let media_id = uuid::Uuid::now_v7().to_string();
        let key = feedback_media_key(&media_id, kind.ext());
        let len = bytes.len();
        if let Err(e) = state.photos.put(&key, bytes.into()).await {
            for (_, _, k, _) in &stored {
                let _ = state.photos.delete(k).await;
            }
            return Err(ApiError::internal(e));
        }
        stored.push((media_id, kind, key, len));
    }
    let body = feedback::with_media(&rendered.main, &published, stored.len());
    let labels: Vec<&str> = rendered.labels.iter().map(String::as_str).collect();
    let issue = gh.create_issue(&rendered.title, &body, &labels).await;
    let (number, url) = match issue {
        Ok(v) => v,
        Err(e) => {
            for (_, _, k, _) in &stored {
                let _ = state.photos.delete(k).await;
            }
            return Err(upstream(e));
        }
    };
    let mut tx = state.pool.begin_with("BEGIN IMMEDIATE").await?;
    let inserted = sqlx::query(
        "INSERT INTO feedback_reports (id, account_id, issue_number, issue_url, issue_body, category, surface, created_at)
         VALUES (?, ?, ?, ?, ?, ?, ?, ?) ON CONFLICT (id) DO NOTHING",
    )
    .bind(&id)
    .bind(&actor.id)
    .bind(number)
    .bind(&url)
    .bind(&rendered.main)
    .bind(draft.category.code())
    .bind(&draft.surface)
    .bind(&now)
    .execute(&mut *tx)
    .await?;
    if inserted.rows_affected() == 0 {
        drop(tx);
        for (_, _, k, _) in &stored {
            let _ = state.photos.delete(k).await;
        }
        let (reference, url) = existing(&state, &id, &actor.id)
            .await?
            .ok_or_else(ApiError::not_found)?;
        return Ok(created(reference, &url));
    }
    let mut position = 0i64;
    for p in &published {
        position += 1;
        sqlx::query(
            "INSERT INTO feedback_media (id, feedback_id, position, kind, status, bytes, public_url, created_at, decided_at)
             VALUES (?, ?, ?, ?, 'approved', ?, ?, ?, ?)",
        )
        .bind(uuid::Uuid::now_v7().to_string())
        .bind(&id)
        .bind(position)
        .bind(p.kind.code())
        .bind(screenshot.as_ref().map_or(0, |s| s.len() as i64))
        .bind(&p.url)
        .bind(&now)
        .bind(&now)
        .execute(&mut *tx)
        .await?;
    }
    for (media_id, kind, key, len) in &stored {
        position += 1;
        sqlx::query(
            "INSERT INTO feedback_media (id, feedback_id, position, kind, status, storage_key, bytes, created_at)
             VALUES (?, ?, ?, ?, 'pending', ?, ?, ?)",
        )
        .bind(media_id)
        .bind(&id)
        .bind(position)
        .bind(kind.code())
        .bind(key)
        .bind(*len as i64)
        .bind(&now)
        .execute(&mut *tx)
        .await?;
    }
    tx.commit().await?;
    tracing::info!(
        issue = number,
        pending = stored.len(),
        "feedback issue created"
    );
    Ok(created(number, &url))
}

pub async fn preview(
    State(state): State<AppState>,
    MeUser(actor): MeUser,
    ApiJson(input): ApiJson<Value>,
) -> ApiResult<Json<Value>> {
    github(&state)?;
    state
        .limiter
        .check(
            &format!("feedback-preview:{}", actor.id),
            PREVIEWS_PER_HOUR,
            std::time::Duration::from_secs(3600),
        )
        .map_err(ApiError::rate_limited)?;
    let fields = input.as_object().cloned().unwrap_or_default();
    let draft = validate(&fields, false)?;
    let rendered = render(&state, &actor.id, &actor.pseudonym, &draft).await?;
    let screenshot = fields
        .get("screenshot")
        .and_then(Value::as_bool)
        .unwrap_or(false);
    let attachments = fields
        .get("attachments")
        .and_then(Value::as_u64)
        .unwrap_or(0)
        .min((feedback::PHOTOS_MAX + feedback::VIDEOS_MAX) as u64) as usize;
    let shot = screenshot.then(|| PublishedMedia {
        kind: MediaKind::Screenshot,
        url: "capture-masquee.jpg".into(),
    });
    let body = feedback::with_media(&rendered.main, shot.as_slice(), attachments);
    Ok(Json(
        json!({ "title": rendered.title, "body": body, "labels": rendered.labels }),
    ))
}

pub async fn admin_list(
    State(state): State<AppState>,
    AuthUser(actor): AuthUser,
) -> ApiResult<Json<Value>> {
    actor.require_admin_session()?;
    let rows = sqlx::query(
        "SELECT f.id, f.issue_number, f.issue_url, f.category, f.surface, f.created_at, f.account_id, u.pseudonym,
                (SELECT COUNT(*) FROM feedback_media m WHERE m.feedback_id = f.id AND m.status = 'pending') AS pending
         FROM feedback_reports f JOIN users u ON u.id = f.account_id
         ORDER BY f.created_at DESC LIMIT 500",
    )
    .fetch_all(&state.pool)
    .await?;
    let items: Vec<Value> = rows
        .iter()
        .map(|r| {
            json!({
                "id": r.get::<String, _>("id"),
                "reference": r.get::<i64, _>("issue_number"),
                "url": r.get::<String, _>("issue_url"),
                "category": r.get::<String, _>("category"),
                "surface": r.get::<String, _>("surface"),
                "created_at": r.get::<String, _>("created_at"),
                "pending_media": r.get::<i64, _>("pending"),
                "account": { "id": r.get::<String, _>("account_id"), "pseudonym": r.get::<String, _>("pseudonym") },
            })
        })
        .collect();
    Ok(Json(json!({ "items": items })))
}

pub async fn admin_media(
    State(state): State<AppState>,
    AuthUser(actor): AuthUser,
) -> ApiResult<Json<Value>> {
    actor.require_admin_session()?;
    let rows = sqlx::query(
        "SELECT m.id, m.feedback_id, m.kind, m.bytes, m.created_at, f.issue_number, f.issue_url, f.account_id, u.pseudonym
         FROM feedback_media m JOIN feedback_reports f ON f.id = m.feedback_id JOIN users u ON u.id = f.account_id
         WHERE m.status = 'pending' ORDER BY m.created_at, m.position LIMIT 500",
    )
    .fetch_all(&state.pool)
    .await?;
    let items: Vec<Value> = rows
        .iter()
        .map(|r| {
            json!({
                "id": r.get::<String, _>("id"),
                "feedback_id": r.get::<String, _>("feedback_id"),
                "reference": r.get::<i64, _>("issue_number"),
                "url": r.get::<String, _>("issue_url"),
                "kind": r.get::<String, _>("kind"),
                "bytes": r.get::<i64, _>("bytes"),
                "created_at": r.get::<String, _>("created_at"),
                "account": { "id": r.get::<String, _>("account_id"), "pseudonym": r.get::<String, _>("pseudonym") },
            })
        })
        .collect();
    Ok(Json(json!({ "items": items })))
}

struct Pending {
    feedback_id: String,
    kind: MediaKind,
    key: String,
    position: i64,
    created_at: String,
}

async fn load_pending(state: &AppState, id: &str) -> ApiResult<Pending> {
    let row = sqlx::query(
        "SELECT m.feedback_id, m.kind, m.storage_key, m.position, f.created_at FROM feedback_media m
         JOIN feedback_reports f ON f.id = m.feedback_id WHERE m.id = ? AND m.status = 'pending'",
    )
    .bind(id)
    .fetch_optional(&state.pool)
    .await?
    .ok_or_else(ApiError::not_found)?;
    Ok(Pending {
        feedback_id: row.get("feedback_id"),
        kind: MediaKind::parse(&row.get::<String, _>("kind")),
        key: row
            .get::<Option<String>, _>("storage_key")
            .ok_or_else(ApiError::not_found)?,
        position: row.get("position"),
        created_at: row.get("created_at"),
    })
}

pub async fn admin_media_get(
    State(state): State<AppState>,
    AuthUser(actor): AuthUser,
    Path(id): Path<String>,
) -> ApiResult<Response> {
    actor.require_admin_session()?;
    let p = load_pending(&state, &id).await?;
    let bytes = state
        .photos
        .get(&p.key)
        .await
        .map_err(ApiError::internal)?
        .ok_or_else(ApiError::not_found)?;
    let mut res = (StatusCode::OK, bytes).into_response();
    let h = res.headers_mut();
    h.insert(
        header::CONTENT_TYPE,
        HeaderValue::from_static(if p.kind == MediaKind::Video {
            "video/mp4"
        } else {
            "image/jpeg"
        }),
    );
    h.insert(header::CACHE_CONTROL, HeaderValue::from_static("no-store"));
    h.insert(
        header::CONTENT_DISPOSITION,
        HeaderValue::from_static("inline"),
    );
    Ok(res)
}

async fn refresh_issue(state: &AppState, gh: &Github<'_>, feedback_id: &str) -> Result<(), String> {
    let (number, main): (i64, String) =
        sqlx::query_as("SELECT issue_number, issue_body FROM feedback_reports WHERE id = ?")
            .bind(feedback_id)
            .fetch_one(&state.pool)
            .await
            .map_err(|e| e.to_string())?;
    let rows = sqlx::query("SELECT kind, status, public_url FROM feedback_media WHERE feedback_id = ? ORDER BY position")
        .bind(feedback_id)
        .fetch_all(&state.pool)
        .await
        .map_err(|e| e.to_string())?;
    let mut published = Vec::new();
    let mut pending = 0;
    for r in rows {
        match (
            r.get::<String, _>("status").as_str(),
            r.get::<Option<String>, _>("public_url"),
        ) {
            ("approved", Some(url)) => published.push(PublishedMedia {
                kind: MediaKind::parse(&r.get::<String, _>("kind")),
                url,
            }),
            ("pending", _) => pending += 1,
            _ => {}
        }
    }
    gh.update_issue(number, &feedback::with_media(&main, &published, pending))
        .await
}

pub async fn admin_media_approve(
    State(state): State<AppState>,
    AuthUser(actor): AuthUser,
    Path(id): Path<String>,
) -> ApiResult<Json<Value>> {
    actor.require_admin_session()?;
    let gh = github(&state)?;
    let p = load_pending(&state, &id).await?;
    let bytes = state
        .photos
        .get(&p.key)
        .await
        .map_err(ApiError::internal)?
        .ok_or_else(ApiError::not_found)?;
    let path = media_path(&p.created_at, &p.feedback_id, p.position, p.kind);
    let url = gh
        .publish_file(
            &path,
            &bytes,
            &format!(
                "Retour {} : pièce jointe {} vérifiée",
                p.feedback_id, p.position
            ),
        )
        .await
        .map_err(upstream)?;
    let done = sqlx::query(
        "UPDATE feedback_media SET status = 'approved', public_url = ?, storage_key = NULL, decided_at = ?, decided_by = ?
         WHERE id = ? AND status = 'pending'",
    )
    .bind(&url)
    .bind(state.clock.stamp())
    .bind(&actor.id)
    .bind(&id)
    .execute(&state.pool)
    .await?;
    if done.rows_affected() == 0 {
        return Err(ApiError::not_found());
    }
    let _ = state.photos.delete(&p.key).await;
    refresh_issue(&state, &gh, &p.feedback_id)
        .await
        .map_err(upstream)?;
    Ok(Json(json!({ "status": "approved", "public_url": url })))
}

pub async fn admin_media_reject(
    State(state): State<AppState>,
    AuthUser(actor): AuthUser,
    Path(id): Path<String>,
) -> ApiResult<Json<Value>> {
    actor.require_admin_session()?;
    let p = load_pending(&state, &id).await?;
    let done = sqlx::query(
        "UPDATE feedback_media SET status = 'rejected', storage_key = NULL, decided_at = ?, decided_by = ?
         WHERE id = ? AND status = 'pending'",
    )
    .bind(state.clock.stamp())
    .bind(&actor.id)
    .bind(&id)
    .execute(&state.pool)
    .await?;
    if done.rows_affected() == 0 {
        return Err(ApiError::not_found());
    }
    let _ = state.photos.delete(&p.key).await;
    if let Ok(gh) = github(&state)
        && let Err(e) = refresh_issue(&state, &gh, &p.feedback_id).await
    {
        tracing::warn!(error = %e, "feedback issue refresh after rejection failed");
    }
    Ok(Json(json!({ "status": "rejected" })))
}
