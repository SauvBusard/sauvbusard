use crate::app::AppState;
use crate::auth::extract::{AuthUser, MeUser};
use crate::domain::spec::valid_id;
use crate::domain::time;
use crate::error::{ApiError, ApiResult, FieldError};
use crate::feedback::github::Github;
use crate::feedback::{self, Category, MediaKind, StoredMedia};
use crate::media::jpeg::{Role, sanitize};
use crate::media::{MediaError, PHOTO_MAX_BYTES, VIDEO_MAX_BYTES, mp4};
use axum::Json;
use axum::extract::{Multipart, State};
use axum::http::StatusCode;
use axum::response::{IntoResponse, Response};
use chrono::Duration;
use serde_json::{Value, json};
use sqlx::Row;

const TEXT_MAX_BYTES: usize = 64 * 1024;

fn unavailable() -> ApiError {
    ApiError::code(StatusCode::SERVICE_UNAVAILABLE, "feedback_unavailable")
}

struct Incoming {
    texts: std::collections::HashMap<String, String>,
    media: Vec<bytes::Bytes>,
}

async fn read(mut mp: Multipart) -> ApiResult<Incoming> {
    let mut form = Incoming {
        texts: Default::default(),
        media: Vec::new(),
    };
    while let Some(field) = mp.next_field().await.map_err(|_| ApiError::too_large())? {
        let name = field.name().unwrap_or_default().to_string();
        if name == "media" {
            if form.media.len() >= feedback::PHOTOS_MAX + feedback::VIDEOS_MAX {
                return Err(ApiError::invalid("media", "too_many"));
            }
            let bytes = field.bytes().await.map_err(|_| ApiError::too_large())?;
            if bytes.len() as u64 > VIDEO_MAX_BYTES {
                return Err(MediaError::too_large("media is too large").into());
            }
            form.media.push(bytes);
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
        form.texts.insert(name, text);
    }
    Ok(form)
}

fn text<'a>(form: &'a Incoming, name: &str) -> Option<&'a str> {
    form.texts
        .get(name)
        .map(|s| s.trim())
        .filter(|s| !s.is_empty())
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
        let since = time::fmt(now - window);
        let rows: Vec<String> = sqlx::query_scalar(
            "SELECT created_at FROM feedback_reports WHERE account_id = ? AND created_at > ? ORDER BY created_at",
        )
        .bind(account)
        .bind(&since)
        .fetch_all(&state.pool)
        .await?;
        if rows.len() as i64 >= limit {
            let oldest = rows
                .first()
                .and_then(|t| chrono::DateTime::parse_from_rfc3339(t).ok())
                .map(|t| t.with_timezone(&chrono::Utc));
            let wait = oldest
                .map(|t| (t + window - now).num_seconds().max(0) as u64 + 1)
                .unwrap_or(60);
            return Err(ApiError::rate_limited(wait));
        }
    }
    Ok(())
}

struct Cleaned {
    kind: MediaKind,
    bytes: Vec<u8>,
}

async fn clean_media(raw: Vec<bytes::Bytes>) -> ApiResult<Vec<Cleaned>> {
    let mut out = Vec::new();
    let (mut photos, mut videos) = (0, 0);
    for bytes in raw {
        let item = if bytes.starts_with(&[0xFF, 0xD8]) {
            photos += 1;
            if bytes.len() > PHOTO_MAX_BYTES {
                return Err(
                    MediaError::too_large(format!("at most {PHOTO_MAX_BYTES} bytes")).into(),
                );
            }
            let clean = tokio::task::spawn_blocking(move || sanitize(&bytes, Role::Image))
                .await
                .map_err(ApiError::internal)??;
            Cleaned {
                kind: MediaKind::Photo,
                bytes: clean.bytes,
            }
        } else if bytes.get(4..8) == Some(b"ftyp") {
            videos += 1;
            let clean = tokio::task::spawn_blocking(move || mp4::process(&bytes))
                .await
                .map_err(ApiError::internal)??;
            Cleaned {
                kind: MediaKind::Video,
                bytes: clean.bytes,
            }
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

fn created(reference: i64, url: &str, admin: bool) -> Response {
    let mut body = json!({ "reference": reference });
    if admin {
        body["url"] = json!(url);
    }
    (StatusCode::CREATED, Json(body)).into_response()
}

pub async fn create(
    State(state): State<AppState>,
    MeUser(actor): MeUser,
    mp: Multipart,
) -> ApiResult<Response> {
    let (Some(token), Some(keys)) = (
        state
            .config
            .feedback_github_token
            .as_deref()
            .filter(|_| state.config.feedback_enabled()),
        state.keys.clone(),
    ) else {
        return Err(unavailable());
    };
    let mut form = read(mp).await?;
    let mut errors = Vec::new();
    let id = text(&form, "id").unwrap_or_default().to_string();
    if !valid_id(&id) {
        errors.push(FieldError::new("id", "invalid"));
    }
    let surface = text(&form, "surface").unwrap_or_default().to_string();
    if !matches!(surface.as_str(), "app" | "site") {
        errors.push(FieldError::new("surface", "invalid"));
    }
    let category = Category::parse(text(&form, "category").unwrap_or_default());
    if category.is_none() {
        errors.push(FieldError::new("category", "invalid"));
    }
    let description = text(&form, "description").unwrap_or_default().to_string();
    if description.is_empty() {
        errors.push(FieldError::new("description", "required"));
    } else if description.chars().count() > feedback::DESCRIPTION_MAX_CHARS {
        errors.push(FieldError::new("description", "too_long"));
    }
    let steps = text(&form, "steps").map(str::to_string);
    if steps
        .as_ref()
        .is_some_and(|s| s.chars().count() > feedback::STEPS_MAX_CHARS)
    {
        errors.push(FieldError::new("steps", "too_long"));
    }
    let context: Value = match form.texts.get("context") {
        Some(raw) if raw.len() <= feedback::CONTEXT_MAX_BYTES => {
            match serde_json::from_str::<Value>(raw) {
                Ok(v) if v.is_object() => v,
                _ => {
                    errors.push(FieldError::new("context", "invalid"));
                    Value::Null
                }
            }
        }
        Some(_) => {
            errors.push(FieldError::new("context", "too_long"));
            Value::Null
        }
        None => {
            errors.push(FieldError::new("context", "required"));
            Value::Null
        }
    };
    if !errors.is_empty() {
        return Err(ApiError::validation(errors));
    }
    let category = category.expect("validated");
    let admin = actor.is_admin();
    if let Some((reference, url)) = existing(&state, &id, &actor.id).await? {
        return Ok(created(reference, &url, admin));
    }
    check_rate(&state, &actor.id).await?;
    let media = clean_media(std::mem::take(&mut form.media)).await?;

    let known: Vec<(String, Option<String>)> =
        sqlx::query_as("SELECT pseudonym, display_name FROM users")
            .fetch_all(&state.pool)
            .await?;
    let mut names: Vec<&str> = vec![actor.pseudonym.as_str()];
    for (pseudonym, display) in &known {
        names.push(pseudonym);
        names.extend(display.as_deref());
    }
    let context = feedback::clean_context(&context, &names);
    let logs = text(&form, "logs").map(|l| feedback::clean_logs(l, &names));
    let reporter = keys.hash_code("feedback-reporter", &actor.id)[..12].to_string();

    let github = Github {
        api: &state.config.feedback_github_api,
        repo: &state.config.feedback_github_repo,
        token,
    };
    let now = state.clock.now();
    let folder = format!("media/{}/{id}", now.format("%Y/%m"));
    let mut stored = Vec::new();
    for (n, m) in media.into_iter().enumerate() {
        let ext = match m.kind {
            MediaKind::Photo => "jpg",
            MediaKind::Video => "mp4",
        };
        let url = github
            .put_file(
                &format!("{folder}/{}.{ext}", n + 1),
                &m.bytes,
                &format!("Retour {id} : média {}", n + 1),
            )
            .await
            .map_err(|e| {
                tracing::warn!(error = %e, "feedback media upload failed");
                unavailable()
            })?;
        stored.push(StoredMedia { kind: m.kind, url });
    }
    let title = feedback::title(&surface, category, &description);
    let body = feedback::body(&feedback::Report {
        surface: &surface,
        category,
        description: &description,
        steps: steps.as_deref(),
        context: &context,
        logs: logs.as_deref(),
        reporter: &reporter,
        media: &stored,
    });
    let (number, url) = github
        .create_issue(&title, &body, &[category.label_name(), surface.as_str()])
        .await
        .map_err(|e| {
            tracing::warn!(error = %e, "feedback issue creation failed");
            unavailable()
        })?;
    let inserted = sqlx::query(
        "INSERT INTO feedback_reports (id, account_id, issue_number, issue_url, category, surface, created_at)
         VALUES (?, ?, ?, ?, ?, ?, ?) ON CONFLICT (id) DO NOTHING",
    )
    .bind(&id)
    .bind(&actor.id)
    .bind(number)
    .bind(&url)
    .bind(category.code())
    .bind(&surface)
    .bind(state.clock.stamp())
    .execute(&state.pool)
    .await?;
    if inserted.rows_affected() == 0
        && let Some((reference, url)) = existing(&state, &id, &actor.id).await?
    {
        return Ok(created(reference, &url, admin));
    }
    tracing::info!(issue = number, "feedback issue created");
    Ok(created(number, &url, admin))
}

pub async fn admin_list(
    State(state): State<AppState>,
    AuthUser(actor): AuthUser,
) -> ApiResult<Json<Value>> {
    actor.require_admin_session()?;
    let rows = sqlx::query(
        "SELECT f.id, f.issue_number, f.issue_url, f.category, f.surface, f.created_at, f.account_id, u.pseudonym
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
                "account": { "id": r.get::<String, _>("account_id"), "pseudonym": r.get::<String, _>("pseudonym") },
            })
        })
        .collect();
    Ok(Json(json!({ "items": items })))
}
