use super::accounts::blocked_for;
use super::token::hash_refresh;
use crate::app::AppState;
use crate::domain::actor::{Actor, load_actor};
use crate::domain::time;
use crate::error::ApiError;
use axum::extract::{MatchedPath, Request, State};
use axum::http::Method;
use axum::http::header::AUTHORIZATION;
use axum::middleware::Next;
use axum::response::Response;
use base64::Engine;
use base64::engine::general_purpose::URL_SAFE_NO_PAD;
use chrono::Duration;
use sqlx::{Row, SqliteConnection};

pub const PREFIX: &str = "sbp_";
pub const MAX_ACTIVE: i64 = 5;
const LAST_USED_STEP: Duration = Duration::hours(1);

pub fn new_secret() -> String {
    use rand::TryRng;
    let mut bytes = [0u8; 32];
    rand::rngs::SysRng
        .try_fill_bytes(&mut bytes)
        .expect("operating system random source");
    format!("{PREFIX}{}", URL_SAFE_NO_PAD.encode(bytes))
}

pub fn hash(secret: &str) -> String {
    hash_refresh(secret)
}

pub async fn revoke_all(
    conn: &mut SqliteConnection,
    account_id: &str,
    at: &str,
) -> Result<u64, sqlx::Error> {
    Ok(sqlx::query(
        "UPDATE personal_tokens SET revoked_at = ? WHERE account_id = ? AND revoked_at IS NULL",
    )
    .bind(at)
    .bind(account_id)
    .execute(conn)
    .await?
    .rows_affected())
}

pub struct Granted {
    pub actor: Actor,
    pub id: String,
    pub name: String,
    pub can_write: bool,
}

pub async fn authenticate(state: &AppState, presented: &str) -> Result<Actor, ApiError> {
    grant(state, presented).await.map(|g| g.actor)
}

pub async fn grant(state: &AppState, presented: &str) -> Result<Granted, ApiError> {
    let now = state.clock.now();
    let mut conn = state.pool.acquire().await?;
    let row = sqlx::query(
        "SELECT id, account_id, name, can_write, last_used_at FROM personal_tokens WHERE token_hash = ? AND revoked_at IS NULL AND expires_at > ?",
    )
    .bind(hash(presented))
    .bind(time::fmt(now))
    .fetch_optional(&mut *conn)
    .await?
    .ok_or_else(|| ApiError::unauthorized("unauthorized"))?;
    let account: String = row.get("account_id");
    let user = sqlx::query("SELECT status, deletion_due_at FROM users WHERE id = ?")
        .bind(&account)
        .fetch_optional(&mut *conn)
        .await?
        .ok_or_else(|| ApiError::unauthorized("unauthorized"))?;
    let status: String = user.get("status");
    if let Some(err) = blocked_for(&mut conn, &account, &status).await? {
        return Err(err);
    }
    if user.get::<Option<String>, _>("deletion_due_at").is_some() {
        return Err(ApiError::forbidden("account_deletion_pending"));
    }
    if status != "active" {
        return Err(ApiError::forbidden("account_pending"));
    }
    let mut actor = load_actor(&mut conn, &account)
        .await?
        .ok_or_else(|| ApiError::unauthorized("unauthorized"))?;
    actor.via = "token";
    actor.require_grade(crate::domain::actor::Role::DataManager)?;
    let stale = row
        .get::<Option<String>, _>("last_used_at")
        .and_then(|t| time::parse(&t))
        .is_none_or(|t| t <= now - LAST_USED_STEP);
    let id: String = row.get("id");
    if stale {
        sqlx::query("UPDATE personal_tokens SET last_used_at = ? WHERE id = ?")
            .bind(time::fmt(now))
            .bind(&id)
            .execute(&mut *conn)
            .await?;
    }
    Ok(Granted {
        actor,
        id,
        name: row.get("name"),
        can_write: row.get::<i64, _>("can_write") == 1,
    })
}

pub const WRITE_LIMIT: u32 = 60;
pub const WRITE_WINDOW: std::time::Duration = std::time::Duration::from_secs(600);
const MAX_WRITE_BODY: usize = 1024 * 1024;
const RESTORABLE: [&str; 4] = ["observation", "nest", "nest_visit", "nest_chick"];

#[derive(Clone)]
pub struct TokenActor(pub Actor);

struct Write {
    target_type: String,
    action: &'static str,
    target_id: Option<String>,
}

enum Access {
    Read,
    Write(Write),
}

fn write(target_type: &str, action: &'static str, target_id: Option<&str>) -> Option<Access> {
    Some(Access::Write(Write {
        target_type: target_type.to_string(),
        action,
        target_id: target_id.map(str::to_string),
    }))
}

fn classify(method: &Method, route: &str, path: &str) -> Option<Access> {
    let segs: Vec<&str> = path.trim_matches('/').split('/').collect();
    let at = |i: usize| segs.get(i).copied();
    let verb = if method == Method::HEAD {
        "GET"
    } else {
        method.as_str()
    };
    match (verb, route) {
        (
            "GET",
            "/observations" | "/observations/{id}" | "/nests" | "/nests/{id}"
            | "/nests/{id}/visits" | "/nests/{id}/chicks",
        ) => Some(Access::Read),
        ("POST", "/observations") => write("observation", "create", None),
        ("PUT", "/observations/{id}") => write("observation", "update", at(1)),
        ("DELETE", "/observations/{id}") => write("observation", "trash", at(1)),
        ("POST", "/nests") => write("nest", "create", None),
        ("PUT", "/nests/{id}") => write("nest", "update", at(1)),
        ("DELETE", "/nests/{id}") => write("nest", "trash", at(1)),
        ("POST", "/nests/{id}/status") => write("nest", "status", at(1)),
        ("POST", "/nests/{id}/visits") => write("nest_visit", "create", None),
        ("PUT", "/nest-visits/{id}") => write("nest_visit", "update", at(1)),
        ("DELETE", "/nest-visits/{id}") => write("nest_visit", "trash", at(1)),
        ("POST", "/nests/{id}/chicks") => write("nest_chick", "create", None),
        ("PUT", "/nest-chicks/{id}") => write("nest_chick", "update", at(1)),
        ("DELETE", "/nest-chicks/{id}") => write("nest_chick", "trash", at(1)),
        ("POST", "/trash/{type}/{id}/restore") => at(1)
            .filter(|k| RESTORABLE.contains(k))
            .and_then(|k| write(k, "restore", at(2))),
        _ => None,
    }
}

fn presented(req: &Request) -> Option<String> {
    req.headers()
        .get(AUTHORIZATION)
        .and_then(|v| v.to_str().ok())
        .and_then(|h| h.strip_prefix("Bearer "))
        .filter(|t| t.starts_with(PREFIX))
        .map(str::to_string)
}

pub async fn gate(
    State(state): State<AppState>,
    req: Request,
    next: Next,
) -> Result<Response, ApiError> {
    let Some(secret) = presented(&req) else {
        return Ok(next.run(req).await);
    };
    let Some(route) = req.extensions().get::<MatchedPath>().map(|m| {
        let r = m.as_str();
        r.strip_prefix("/api/v1").unwrap_or(r).to_string()
    }) else {
        return Ok(next.run(req).await);
    };
    if matches!(route.as_str(), "/health" | "/reference") || route.starts_with("/auth/") {
        return Ok(next.run(req).await);
    }
    let path = req.uri().path();
    let path = path.strip_prefix("/api/v1").unwrap_or(path).to_string();
    let access = classify(req.method(), &route, &path)
        .ok_or_else(|| ApiError::forbidden("personal_token_not_allowed"))?;
    let granted = grant(&state, &secret).await?;
    let Access::Write(mut write) = access else {
        let mut req = req;
        req.extensions_mut().insert(TokenActor(granted.actor));
        return Ok(next.run(req).await);
    };
    if !granted.can_write {
        return Err(ApiError::forbidden("token_scope_insufficient"));
    }
    state
        .limiter
        .check(
            &format!("pat-write:{}", granted.id),
            WRITE_LIMIT,
            WRITE_WINDOW,
        )
        .map_err(ApiError::rate_limited)?;
    let (mut parts, body) = req.into_parts();
    let bytes = axum::body::to_bytes(body, MAX_WRITE_BODY)
        .await
        .map_err(|_| ApiError::too_large())?;
    if write.target_id.is_none() {
        write.target_id = serde_json::from_slice::<serde_json::Value>(&bytes)
            .ok()
            .and_then(|v| v.get("id").and_then(|i| i.as_str()).map(str::to_string));
    }
    let user_id = granted.actor.id.clone();
    parts.extensions.insert(TokenActor(granted.actor));
    let res = next
        .run(Request::from_parts(parts, axum::body::Body::from(bytes)))
        .await;
    if res.status().is_success() {
        sqlx::query(
            "INSERT INTO account_events (id, user_id, kind, actor_id, at, target_type, target_id, token_name, token_action) VALUES (?, ?, 'token_write', ?, ?, ?, ?, ?, ?)",
        )
        .bind(uuid::Uuid::now_v7().to_string())
        .bind(&user_id)
        .bind(&user_id)
        .bind(state.clock.stamp())
        .bind(&write.target_type)
        .bind(&write.target_id)
        .bind(&granted.name)
        .bind(write.action)
        .execute(&state.pool)
        .await?;
    }
    Ok(res)
}
