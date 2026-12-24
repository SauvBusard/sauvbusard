use super::util::*;
use crate::app::AppState;
use crate::auth::extract::{ApiJson, AuthUser};
use crate::domain::actor::Role;
use crate::domain::spec::valid_id;
use crate::error::{ApiError, ApiResult, FieldError};
use axum::Json;
use axum::extract::{Path, Query, State};
use axum::http::StatusCode;
use serde_json::{Value, json};
use sqlx::Row;
use sqlx::sqlite::SqliteRow;

pub const MAX_VIEWS: i64 = 200;
const KINDS: [&str; 9] = [
    "map",
    "observations",
    "nests",
    "media",
    "analysis",
    "sql",
    "admin_users",
    "admin_trash",
    "admin_events",
];

pub fn view_json(r: &SqliteRow) -> Value {
    json!({
        "id": r.get::<String, _>("id"),
        "kind": r.get::<String, _>("kind"),
        "name": r.get::<String, _>("name"),
        "state": r.get::<String, _>("state"),
        "pinned": r.get::<i64, _>("pinned") == 1,
        "created_at": r.get::<String, _>("created_at"),
        "updated_at": r.get::<String, _>("updated_at"),
    })
}

pub async fn list(
    State(state): State<AppState>,
    AuthUser(actor): AuthUser,
    Query(p): Query<Params>,
) -> ApiResult<Json<Value>> {
    actor.require_grade(Role::ConfirmedObserver)?;
    let kind = list_of(&p, "kind", &KINDS)?;
    let mut qb =
        sqlx::QueryBuilder::<sqlx::Sqlite>::new("SELECT * FROM saved_views WHERE user_id = ");
    qb.push_bind(actor.id.clone());
    if let [k] = kind.as_slice() {
        qb.push(" AND kind = ").push_bind(k.clone());
    } else if kind.len() > 1 {
        return Err(ApiError::invalid("kind", "a single kind"));
    }
    qb.push(" ORDER BY updated_at DESC, id DESC");
    let rows = qb.build().fetch_all(&state.pool).await?;
    Ok(Json(Value::Array(rows.iter().map(view_json).collect())))
}

pub async fn put(
    State(state): State<AppState>,
    AuthUser(actor): AuthUser,
    Path(id): Path<String>,
    ApiJson(body): ApiJson<Value>,
) -> ApiResult<Json<Value>> {
    actor.require_grade(Role::ConfirmedObserver)?;
    let mut errors = Vec::new();
    if !valid_id(&id) {
        errors.push(FieldError::new("id", "must be a lowercase UUID"));
    }
    let kind = body.get("kind").and_then(Value::as_str).unwrap_or_default();
    if !KINDS.contains(&kind) {
        errors.push(FieldError::new("kind", "unknown kind"));
    }
    let name = body
        .get("name")
        .and_then(Value::as_str)
        .map(str::trim)
        .unwrap_or_default();
    if name.is_empty() || name.chars().count() > 80 {
        errors.push(FieldError::new("name", "between 1 and 80 characters"));
    }
    let view_state = body.get("state").and_then(Value::as_str);
    match view_state {
        None => errors.push(FieldError::new("state", "required")),
        Some(s) => {
            let max = if kind == "sql" { 20_000 } else { 4096 };
            if s.chars().count() > max {
                errors.push(FieldError::new(
                    "state",
                    format!("at most {max} characters"),
                ));
            }
        }
    }
    let pinned = match body.get("pinned") {
        None | Some(Value::Null) => false,
        Some(Value::Bool(b)) => *b,
        Some(_) => {
            errors.push(FieldError::new("pinned", "must be a boolean"));
            false
        }
    };
    if !errors.is_empty() {
        return Err(ApiError::validation(errors));
    }
    let now = state.clock.stamp();
    let mut tx = state.pool.begin_with("BEGIN IMMEDIATE").await?;
    let owner: Option<String> = sqlx::query_scalar("SELECT user_id FROM saved_views WHERE id = ?")
        .bind(&id)
        .fetch_optional(&mut *tx)
        .await?;
    match owner {
        Some(o) if o != actor.id => return Err(ApiError::not_found()),
        Some(_) => {
            sqlx::query(
                "UPDATE saved_views SET kind = ?, name = ?, state = ?, pinned = ?, updated_at = ? WHERE id = ?",
            )
            .bind(kind)
            .bind(name)
            .bind(view_state)
            .bind(pinned as i64)
            .bind(&now)
            .bind(&id)
            .execute(&mut *tx)
            .await?;
        }
        None => {
            let count: i64 =
                sqlx::query_scalar("SELECT COUNT(*) FROM saved_views WHERE user_id = ?")
                    .bind(&actor.id)
                    .fetch_one(&mut *tx)
                    .await?;
            if count >= MAX_VIEWS {
                return Err(ApiError::invalid(
                    "id",
                    "at most 200 saved views per account",
                ));
            }
            sqlx::query(
                "INSERT INTO saved_views (id, user_id, kind, name, state, pinned, created_at, updated_at) VALUES (?, ?, ?, ?, ?, ?, ?, ?)",
            )
            .bind(&id)
            .bind(&actor.id)
            .bind(kind)
            .bind(name)
            .bind(view_state)
            .bind(pinned as i64)
            .bind(&now)
            .bind(&now)
            .execute(&mut *tx)
            .await?;
        }
    }
    let row = sqlx::query("SELECT * FROM saved_views WHERE id = ?")
        .bind(&id)
        .fetch_one(&mut *tx)
        .await?;
    tx.commit().await?;
    Ok(Json(view_json(&row)))
}

pub async fn delete(
    State(state): State<AppState>,
    AuthUser(actor): AuthUser,
    Path(id): Path<String>,
) -> ApiResult<StatusCode> {
    actor.require_grade(Role::ConfirmedObserver)?;
    sqlx::query("DELETE FROM saved_views WHERE id = ? AND user_id = ?")
        .bind(&id)
        .bind(&actor.id)
        .execute(&state.pool)
        .await?;
    Ok(StatusCode::NO_CONTENT)
}
