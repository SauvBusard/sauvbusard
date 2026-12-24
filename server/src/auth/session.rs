use super::accounts::{blocked_for, revoke_all_families};
use super::extract::{ClientIp, MeUser};
use super::{me_json, token};
use crate::app::AppState;
use crate::domain::time;
use crate::error::{ApiError, ApiResult};
use axum::Json;
use axum::body::Bytes;
use axum::extract::{Path, State};
use axum::http::header::{COOKIE, ORIGIN, SET_COOKIE, USER_AGENT};
use axum::http::{HeaderMap, HeaderValue, StatusCode};
use axum::response::{IntoResponse, Response};
use chrono::Duration;
use serde::Deserialize;
use serde_json::{Value, json};
use sqlx::{Row, SqliteConnection};

pub const COOKIE_NAME: &str = "sb_refresh";
pub const COOKIE_PATH: &str = "/api/v1/auth";
const REFRESH_DAYS: i64 = 30;
const REFRESH_GRACE_S: i64 = 10;
const REQUESTED_WITH: &str = "sauvbusard";

pub struct FamilySpec {
    pub id: String,
    pub mfa: bool,
    pub web: bool,
    pub expires_at: Option<String>,
    pub device: Option<String>,
}

impl FamilySpec {
    pub fn new(state: &AppState, mfa: bool, web: bool, remember: bool) -> Self {
        Self {
            id: uuid::Uuid::now_v7().to_string(),
            mfa,
            web,
            expires_at: (web && !remember).then(|| {
                state
                    .clock
                    .stamp_in(Duration::hours(state.config.web_session_ttl_h as i64))
            }),
            device: None,
        }
    }

    pub fn device(mut self, headers: &HeaderMap) -> Self {
        self.device = device_label(headers);
        self
    }
}

pub fn device_label(headers: &HeaderMap) -> Option<String> {
    let ua = headers.get(USER_AGENT)?.to_str().ok()?;
    let browser = if ua.starts_with("Dart/") {
        "Application SauvBusard"
    } else if ua.contains("Edg/") {
        "Edge"
    } else if ua.contains("OPR/") {
        "Opera"
    } else if ua.contains("Firefox/") {
        "Firefox"
    } else if ua.contains("Chrome/") || ua.contains("Chromium/") {
        "Chrome"
    } else if ua.contains("Safari/") {
        "Safari"
    } else {
        return None;
    };
    let system = if ua.contains("Android") {
        Some("Android")
    } else if ua.contains("iPhone") || ua.contains("iPad") {
        Some("iOS")
    } else if ua.contains("Windows") {
        Some("Windows")
    } else if ua.contains("Mac OS X") || ua.contains("Macintosh") {
        Some("macOS")
    } else if ua.contains("Linux") || ua.contains("X11") {
        Some("Linux")
    } else {
        None
    };
    Some(match system {
        Some(os) => format!("{browser} sur {os}"),
        None => browser.to_string(),
    })
}

pub struct SessionOut {
    pub body: Value,
    pub cookie: Option<String>,
}

impl SessionOut {
    pub fn with(mut self, key: &str, value: Value) -> Self {
        self.body[key] = value;
        self
    }

    pub fn respond(self, status: StatusCode) -> Response {
        let mut res = (status, Json(self.body)).into_response();
        if let Some(c) = self.cookie
            && let Ok(v) = HeaderValue::from_str(&c)
        {
            res.headers_mut().append(SET_COOKIE, v);
        }
        res
    }
}

pub fn cookie_header(value: &str, max_age_s: i64) -> String {
    format!(
        "{COOKIE_NAME}={value}; HttpOnly; Secure; SameSite=Strict; Path={COOKIE_PATH}; Max-Age={}",
        max_age_s.max(0)
    )
}

pub async fn issue_pair(
    state: &AppState,
    conn: &mut SqliteConnection,
    user_id: &str,
    role: &str,
    spec: &FamilySpec,
) -> ApiResult<SessionOut> {
    let refresh = token::new_refresh_token();
    let hash = token::hash_refresh(&refresh);
    let now = state.clock.now();
    let days = if spec.web {
        state.config.web_session_remember_days as i64
    } else {
        REFRESH_DAYS
    };
    let mut expires = now + Duration::days(days);
    if let Some(limit) = spec.expires_at.as_deref().and_then(time::parse) {
        expires = expires.min(limit);
    }
    sqlx::query(
        "INSERT INTO refresh_tokens (token_hash, user_id, family_id, issued_at, expires_at, mfa, web, family_expires_at, device)
         VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)",
    )
    .bind(hash)
    .bind(user_id)
    .bind(&spec.id)
    .bind(time::fmt(now))
    .bind(time::fmt(expires))
    .bind(i64::from(spec.mfa))
    .bind(i64::from(spec.web))
    .bind(&spec.expires_at)
    .bind(&spec.device)
    .execute(&mut *conn)
    .await?;
    let access = token::issue_access(
        state.config.jwt_secret_bytes(),
        user_id,
        role,
        spec.mfa,
        &spec.id,
        state.config.access_token_ttl_s,
    )
    .map_err(ApiError::internal)?;
    let me = me_json(
        conn,
        user_id,
        (
            &state.config.privacy_policy_version,
            &state.config.terms_version,
        ),
        spec.mfa,
    )
    .await?;
    let cookie = spec
        .web
        .then(|| cookie_header(&refresh, (expires - now).num_seconds()));
    Ok(SessionOut {
        body: json!({
            "access_token": access,
            "refresh_token": if spec.web { Value::Null } else { Value::String(refresh) },
            "token_type": "Bearer",
            "expires_in": state.config.access_token_ttl_s,
            "user": me,
        }),
        cookie,
    })
}

#[derive(Deserialize, Default)]
pub struct RefreshReq {
    refresh_token: Option<String>,
}

fn parse_optional(bytes: &Bytes) -> ApiResult<RefreshReq> {
    if bytes.iter().all(u8::is_ascii_whitespace) {
        return Ok(RefreshReq::default());
    }
    serde_json::from_slice(bytes)
        .map_err(|e| ApiError::validation(super::extract::serde_errors(&e)))
}

fn cookie_token(headers: &HeaderMap) -> Option<String> {
    headers
        .get_all(COOKIE)
        .iter()
        .filter_map(|v| v.to_str().ok())
        .flat_map(|v| v.split(';'))
        .filter_map(|p| p.trim().split_once('='))
        .find(|(k, v)| *k == COOKIE_NAME && !v.is_empty())
        .map(|(_, v)| v.to_string())
}

pub fn check_web_request(state: &AppState, headers: &HeaderMap) -> ApiResult<()> {
    let with = headers
        .get("x-requested-with")
        .and_then(|v| v.to_str().ok());
    if with != Some(REQUESTED_WITH) {
        return Err(ApiError::forbidden("forbidden"));
    }
    let origin = headers.get(ORIGIN).and_then(|v| v.to_str().ok());
    match origin {
        Some(o) if state.config.cors_origins.iter().any(|c| c.trim() == o) => Ok(()),
        _ => Err(ApiError::forbidden("forbidden")),
    }
}

fn presented_token(
    state: &AppState,
    headers: &HeaderMap,
    bytes: &Bytes,
) -> ApiResult<(Option<String>, bool)> {
    let req = parse_optional(bytes)?;
    if let Some(t) = req.refresh_token {
        return Ok((Some(t), false));
    }
    match cookie_token(headers) {
        Some(t) => {
            check_web_request(state, headers)?;
            Ok((Some(t), true))
        }
        None => Ok((None, false)),
    }
}

const SESSION_CALLS_PER_LOGIN_BUDGET: u32 = 6;

fn throttle_session_calls(state: &AppState, ip: &str) -> ApiResult<()> {
    state
        .limiter
        .check(
            &format!("session:{ip}"),
            state.config.auth_rate_limit_per_min * SESSION_CALLS_PER_LOGIN_BUDGET,
            std::time::Duration::from_secs(60),
        )
        .map_err(ApiError::rate_limited)
}

pub async fn refresh(
    State(state): State<AppState>,
    ClientIp(ip): ClientIp,
    headers: HeaderMap,
    body: Bytes,
) -> ApiResult<Response> {
    throttle_session_calls(&state, &ip)?;
    let (presented, _) = presented_token(&state, &headers, &body)?;
    let Some(presented) = presented else {
        return Err(ApiError::unauthorized("refresh_invalid"));
    };
    let hash = token::hash_refresh(&presented);
    let mut tx = state.pool.begin_with("BEGIN IMMEDIATE").await?;
    let row = sqlx::query(
        "SELECT user_id, family_id, expires_at, revoked_at, mfa, web, family_expires_at, device FROM refresh_tokens WHERE token_hash = ?",
    )
    .bind(&hash)
    .fetch_optional(&mut *tx)
    .await?;
    let Some(row) = row else {
        return Err(ApiError::unauthorized("refresh_invalid"));
    };
    let user_id: String = row.get("user_id");
    let family_id: String = row.get("family_id");
    let now = state.clock.now();
    let at = time::fmt(now);
    let revoked_at: Option<String> = row.get("revoked_at");
    let mut within_grace = false;
    if let Some(revoked_at) = &revoked_at {
        let recent =
            time::parse(revoked_at).is_some_and(|t| now - t <= Duration::seconds(REFRESH_GRACE_S));
        if recent {
            within_grace = sqlx::query_scalar::<_, i64>(
                "SELECT EXISTS(SELECT 1 FROM refresh_tokens WHERE family_id = ? AND revoked_at IS NULL AND issued_at >= ?)",
            )
            .bind(&family_id)
            .bind(revoked_at)
            .fetch_one(&mut *tx)
            .await?
                == 1;
        }
    }
    if revoked_at.is_some() && !within_grace {
        sqlx::query(
            "UPDATE refresh_tokens SET revoked_at = ? WHERE family_id = ? AND revoked_at IS NULL",
        )
        .bind(&at)
        .bind(&family_id)
        .execute(&mut *tx)
        .await?;
        tx.commit().await?;
        return Err(ApiError::unauthorized("refresh_reused"));
    }
    let expired = |s: Option<String>| s.and_then(|s| time::parse(&s)).is_some_and(|t| t <= now);
    if expired(Some(row.get("expires_at"))) || expired(row.get("family_expires_at")) {
        return Err(ApiError::unauthorized("refresh_invalid"));
    }
    let user = sqlx::query("SELECT role, status FROM users WHERE id = ?")
        .bind(&user_id)
        .fetch_optional(&mut *tx)
        .await?;
    let Some(user) = user else {
        return Err(ApiError::unauthorized("refresh_invalid"));
    };
    if let Some(err) = blocked_for(&mut tx, &user_id, &user.get::<String, _>("status")).await? {
        revoke_all_families(&mut tx, &user_id, &at).await?;
        tx.commit().await?;
        return Err(err);
    }
    if row.get::<i64, _>("web") == 1
        && let Err(err) = super::check_web_grade(
            super::SessionKind::Web,
            &user.get::<String, _>("role"),
            &user.get::<String, _>("status"),
        )
    {
        sqlx::query(
            "UPDATE refresh_tokens SET revoked_at = ? WHERE family_id = ? AND revoked_at IS NULL",
        )
        .bind(&at)
        .bind(&family_id)
        .execute(&mut *tx)
        .await?;
        tx.commit().await?;
        return Err(err);
    }
    if !within_grace {
        sqlx::query("UPDATE refresh_tokens SET revoked_at = ? WHERE token_hash = ?")
            .bind(&at)
            .bind(&hash)
            .execute(&mut *tx)
            .await?;
    }
    sqlx::query("UPDATE users SET last_seen_at = ? WHERE id = ?")
        .bind(&at)
        .bind(&user_id)
        .execute(&mut *tx)
        .await?;
    let spec = FamilySpec {
        id: family_id,
        mfa: row.get::<i64, _>("mfa") == 1,
        web: row.get::<i64, _>("web") == 1,
        expires_at: row.get("family_expires_at"),
        device: row.get("device"),
    };
    let out = issue_pair(
        &state,
        &mut tx,
        &user_id,
        &user.get::<String, _>("role"),
        &spec,
    )
    .await?;
    tx.commit().await?;
    Ok(out.respond(StatusCode::OK))
}

pub async fn logout(
    State(state): State<AppState>,
    ClientIp(ip): ClientIp,
    headers: HeaderMap,
    body: Bytes,
) -> ApiResult<Response> {
    throttle_session_calls(&state, &ip)?;
    let (presented, from_cookie) = presented_token(&state, &headers, &body)?;
    if let Some(t) = presented {
        let hash = token::hash_refresh(&t);
        let at = state.clock.stamp();
        sqlx::query(
            "UPDATE refresh_tokens SET revoked_at = ? WHERE revoked_at IS NULL AND family_id IN (SELECT family_id FROM refresh_tokens WHERE token_hash = ?)",
        )
        .bind(at)
        .bind(hash)
        .execute(&state.pool)
        .await?;
    }
    let mut res = StatusCode::NO_CONTENT.into_response();
    if from_cookie {
        res.headers_mut().append(
            SET_COOKIE,
            HeaderValue::from_str(&cookie_header("", 0)).map_err(ApiError::internal)?,
        );
    }
    Ok(res)
}

pub async fn family_flags(
    conn: &mut SqliteConnection,
    family_id: &str,
) -> Result<Option<(bool, bool, Option<String>)>, sqlx::Error> {
    let row = sqlx::query(
        "SELECT mfa, web, family_expires_at FROM refresh_tokens WHERE family_id = ? LIMIT 1",
    )
    .bind(family_id)
    .fetch_optional(conn)
    .await?;
    Ok(row.map(|r| {
        (
            r.get::<i64, _>("mfa") == 1,
            r.get::<i64, _>("web") == 1,
            r.get("family_expires_at"),
        )
    }))
}

pub async fn list(State(state): State<AppState>, MeUser(actor): MeUser) -> ApiResult<Json<Value>> {
    let now = time::fmt(state.clock.now());
    let rows = sqlx::query(
        "SELECT family_id, MIN(issued_at) AS created_at, MAX(issued_at) AS last_used_at, MAX(web) AS web, MAX(device) AS device
         FROM refresh_tokens WHERE user_id = ?1 GROUP BY family_id
         HAVING SUM(revoked_at IS NULL AND expires_at > ?2 AND (family_expires_at IS NULL OR family_expires_at > ?2)) > 0
         ORDER BY last_used_at DESC, family_id",
    )
    .bind(&actor.id)
    .bind(&now)
    .fetch_all(&state.pool)
    .await?;
    let items: Vec<Value> = rows
        .iter()
        .map(|r| {
            let id: String = r.get("family_id");
            json!({
                "current": id == actor.sid,
                "id": id,
                "device": r.get::<Option<String>, _>("device"),
                "web": r.get::<i64, _>("web") == 1,
                "created_at": r.get::<String, _>("created_at"),
                "last_used_at": r.get::<String, _>("last_used_at"),
            })
        })
        .collect();
    Ok(Json(Value::Array(items)))
}

pub async fn revoke(
    State(state): State<AppState>,
    MeUser(actor): MeUser,
    Path(id): Path<String>,
) -> ApiResult<StatusCode> {
    let done = sqlx::query(
        "UPDATE refresh_tokens SET revoked_at = ? WHERE family_id = ? AND user_id = ? AND revoked_at IS NULL",
    )
    .bind(state.clock.stamp())
    .bind(&id)
    .bind(&actor.id)
    .execute(&state.pool)
    .await?
    .rows_affected();
    if done == 0 {
        return Err(ApiError::not_found());
    }
    Ok(StatusCode::NO_CONTENT)
}

#[cfg(test)]
mod tests {
    use super::*;

    fn label(ua: &str) -> Option<String> {
        let mut h = HeaderMap::new();
        h.insert(USER_AGENT, HeaderValue::from_str(ua).unwrap());
        device_label(&h)
    }

    #[test]
    fn user_agents_reduce_to_a_browser_and_system_family() {
        let cases = [
            (
                "Mozilla/5.0 (X11; Linux x86_64; rv:130.0) Gecko/20100101 Firefox/130.0",
                "Firefox sur Linux",
            ),
            (
                "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/128.0.0.0 Safari/537.36 Edg/128.0.0.0",
                "Edge sur Windows",
            ),
            (
                "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Safari/605.1.15",
                "Safari sur macOS",
            ),
            (
                "Mozilla/5.0 (Linux; Android 14; Pixel 8) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/128.0.0.0 Mobile Safari/537.36",
                "Chrome sur Android",
            ),
            ("Dart/3.5 (dart:io)", "Application SauvBusard"),
        ];
        for (ua, expected) in cases {
            assert_eq!(label(ua).as_deref(), Some(expected), "{ua}");
        }
        assert_eq!(label("curl/8.0"), None);
    }
}
