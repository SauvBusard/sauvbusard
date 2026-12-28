use crate::app::AppState;
use crate::domain::actor::Actor;
use crate::domain::spec::valid_id;
use crate::error::{ApiError, ApiResult, FieldError};
use crate::media::MediaError;
use axum::extract::Multipart;
use axum::http::StatusCode;
use bytes::Bytes;
use sqlx::sqlite::SqliteRow;
use sqlx::{Row, SqliteConnection};
use std::collections::HashMap;

pub struct Form {
    pub texts: HashMap<String, String>,
    pub files: HashMap<String, Bytes>,
}

pub async fn read_form(mut mp: Multipart, files: &[(&str, usize)]) -> ApiResult<Form> {
    let mut form = Form {
        texts: HashMap::new(),
        files: HashMap::new(),
    };
    while let Some(field) = mp.next_field().await.map_err(|_| ApiError::too_large())? {
        let name = field.name().unwrap_or_default().to_string();
        if let Some((_, max)) = files.iter().find(|(n, _)| *n == name) {
            let bytes = field.bytes().await.map_err(|_| ApiError::too_large())?;
            if bytes.len() > *max {
                return Err(MediaError::too_large(format!("{name} is too large")).into());
            }
            form.files.insert(name, bytes);
        } else {
            let text = field
                .text()
                .await
                .map_err(|_| ApiError::invalid(&name, "unreadable"))?;
            form.texts.insert(name, text);
        }
    }
    Ok(form)
}

pub struct Target {
    pub id: String,
    pub observation_id: Option<String>,
    pub nest_id: Option<String>,
}

impl Target {
    pub fn parse(
        form: &Form,
        required_files: &[&str],
        extra: &mut Vec<FieldError>,
    ) -> Option<Self> {
        let id = form.texts.get("id").filter(|i| valid_id(i)).cloned();
        if id.is_none() {
            extra.push(FieldError::new("id", "must be a lowercase UUID"));
        }
        let pick = |k: &str| form.texts.get(k).filter(|s| !s.is_empty()).cloned();
        let (observation_id, nest_id) = (pick("observation_id"), pick("nest_id"));
        if observation_id.is_some() == nest_id.is_some() {
            extra.push(FieldError::new(
                "observation_id",
                "exactly one of observation_id and nest_id is required",
            ));
        }
        for f in required_files {
            if !form.files.contains_key(*f) {
                extra.push(FieldError::new(*f, "required"));
            }
        }
        Some(Target {
            id: id?,
            observation_id,
            nest_id,
        })
    }

    pub fn column(&self) -> &'static str {
        if self.observation_id.is_some() {
            "observation_id"
        } else {
            "nest_id"
        }
    }

    pub fn parent_id(&self) -> &str {
        self.observation_id
            .as_deref()
            .or(self.nest_id.as_deref())
            .unwrap_or_default()
    }
}

pub async fn check_parent(
    conn: &mut SqliteConnection,
    actor: &Actor,
    target: &Target,
) -> ApiResult<()> {
    let nest = target.nest_id.is_some();
    let sql = if nest {
        "SELECT author_id, sector_id, deleted_at FROM nests WHERE id = ?"
    } else {
        "SELECT author_id, NULL AS sector_id, deleted_at FROM observations WHERE id = ?"
    };
    let parent = sqlx::query(sql)
        .bind(target.parent_id())
        .fetch_optional(&mut *conn)
        .await?
        .ok_or_else(ApiError::not_found)?;
    if parent.get::<Option<String>, _>("deleted_at").is_some() {
        return Err(ApiError::not_found());
    }
    let author: Option<String> = parent.get("author_id");
    let allowed = if nest {
        actor.can_edit(
            author.as_deref(),
            parent.get::<Option<String>, _>("sector_id").as_deref(),
        )
    } else {
        actor.is_author(author.as_deref())
    };
    if allowed {
        Ok(())
    } else {
        Err(ApiError::forbidden("forbidden"))
    }
}

pub async fn count_for_parent(
    conn: &mut SqliteConnection,
    table: &str,
    target: &Target,
) -> Result<i64, sqlx::Error> {
    sqlx::query_scalar(sqlx::AssertSqlSafe(format!(
        "SELECT COUNT(*) FROM {table} WHERE {} = ? AND deleted_at IS NULL",
        target.column()
    )))
    .bind(target.parent_id())
    .fetch_one(conn)
    .await
}

pub async fn check_storage(
    conn: &mut SqliteConnection,
    state: &AppState,
    extra: u64,
) -> ApiResult<()> {
    let cap = state.config.media_storage_max_bytes;
    if cap == 0 {
        return Ok(());
    }
    let used: i64 = sqlx::query_scalar(
        "SELECT (SELECT COALESCE(SUM(bytes), 0) FROM photos) + (SELECT COALESCE(SUM(bytes + poster_bytes), 0) FROM videos) + (SELECT COALESCE(SUM(membership_card_bytes), 0) FROM users WHERE status NOT IN ('pending', 'rejected'))",
    )
    .fetch_one(conn)
    .await?;
    if used as u64 + extra > cap {
        return Err(storage_full());
    }
    Ok(())
}

const UNAPPROVED_CARD_SHARE: u64 = 20;

pub async fn check_unapproved_card_storage(
    conn: &mut SqliteConnection,
    state: &AppState,
    extra: u64,
) -> ApiResult<()> {
    let cap = state.config.media_storage_max_bytes;
    if cap == 0 {
        return Ok(());
    }
    let used: i64 = sqlx::query_scalar(
        "SELECT COALESCE(SUM(membership_card_bytes), 0) FROM users WHERE status IN ('pending', 'rejected')",
    )
    .fetch_one(conn)
    .await?;
    if used as u64 + extra > cap / UNAPPROVED_CARD_SHARE {
        return Err(storage_full());
    }
    Ok(())
}

fn storage_full() -> ApiError {
    ApiError::code(StatusCode::INSUFFICIENT_STORAGE, "storage_full")
}

pub async fn existing_upload(
    conn: &mut SqliteConnection,
    actor: &Actor,
    table: &str,
    id: &str,
) -> ApiResult<Option<SqliteRow>> {
    let sql = if table == "videos" {
        "SELECT * FROM videos WHERE id = ?"
    } else {
        "SELECT * FROM photos WHERE id = ?"
    };
    let row = sqlx::query(sql).bind(id).fetch_optional(&mut *conn).await?;
    if let Some(row) = &row
        && !actor.is_author(row.get::<Option<String>, _>("author_id").as_deref())
    {
        return Err(ApiError::forbidden("forbidden"));
    }
    Ok(row)
}
