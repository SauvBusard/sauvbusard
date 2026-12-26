use super::accounts::session_blocked;
use super::client_ip::resolve_client;
use crate::app::AppState;
use crate::domain::actor::{Actor, load_actor};
use crate::error::{ApiError, FieldError};
use axum::body::Bytes;
use axum::extract::{ConnectInfo, FromRequest, FromRequestParts, Request};
use axum::http::header::AUTHORIZATION;
use axum::http::request::Parts;
use serde::de::DeserializeOwned;
use sqlx::Row;
use std::net::SocketAddr;

#[derive(Clone, PartialEq, Eq)]
enum Gate {
    Active,
    Pending,
    Rejected(Option<String>),
    Deletion,
}

async fn authenticate(parts: &Parts, state: &AppState) -> Result<(Actor, Gate), ApiError> {
    let header = parts
        .headers
        .get(AUTHORIZATION)
        .and_then(|v| v.to_str().ok())
        .ok_or_else(|| ApiError::unauthorized("unauthorized"))?;
    let token = header
        .strip_prefix("Bearer ")
        .ok_or_else(|| ApiError::unauthorized("unauthorized"))?;
    if token.starts_with(super::pat::PREFIX) {
        return parts
            .extensions
            .get::<super::pat::TokenActor>()
            .map(|t| (t.0.clone(), Gate::Active))
            .ok_or_else(|| ApiError::forbidden("personal_token_not_allowed"));
    }
    let claims = super::token::verify_access(state.config.jwt_secret_bytes(), token).map_err(
        |e| match e {
            super::token::TokenError::Expired => ApiError::unauthorized("token_expired"),
            super::token::TokenError::Invalid => ApiError::unauthorized("unauthorized"),
        },
    )?;
    let mut conn = state.pool.acquire().await?;
    let mut actor = load_actor(&mut conn, &claims.sub)
        .await?
        .ok_or_else(|| ApiError::unauthorized("unauthorized"))?;
    let row = sqlx::query(
        "SELECT status, status_reason, deletion_due_at, totp_enabled_at IS NOT NULL AS totp FROM users WHERE id = ?",
    )
    .bind(&actor.id)
    .fetch_one(&mut *conn)
    .await?;
    if let Some(err) = session_blocked(&row.get::<String, _>("status")) {
        return Err(err);
    }
    let totp = row.get::<i64, _>("totp") == 1;
    actor.mfa = totp && claims.mfa;
    actor.sid = claims.sid.clone();
    actor.via = "app";
    if !claims.sid.is_empty() {
        let (live, mfa_live, web): (i64, i64, i64) = sqlx::query_as(
            "SELECT COUNT(*), COALESCE(MAX(mfa), 0), COALESCE(MAX(web), 0) FROM refresh_tokens WHERE family_id = ? AND user_id = ? AND revoked_at IS NULL",
        )
        .bind(&claims.sid)
        .bind(&actor.id)
        .fetch_one(&mut *conn)
        .await?;
        if live == 0 {
            return Err(ApiError::unauthorized("unauthorized"));
        }
        actor.mfa = actor.mfa || (totp && mfa_live > 0);
        if web > 0 {
            actor.via = "web";
        }
        actor.web = web > 0;
    }
    let gate = if row.get::<Option<String>, _>("deletion_due_at").is_some() {
        Gate::Deletion
    } else if row.get::<String, _>("status") == "pending" {
        Gate::Pending
    } else if row.get::<String, _>("status") == "rejected" {
        Gate::Rejected(row.get("status_reason"))
    } else {
        Gate::Active
    };
    if gate == Gate::Active && actor.web {
        super::web_grade(actor.role)?;
    }
    Ok((actor, gate))
}

fn gate_error(gate: Gate) -> ApiError {
    match gate {
        Gate::Deletion => ApiError::forbidden("account_deletion_pending"),
        Gate::Rejected(reason) => {
            let err = ApiError::forbidden("account_rejected");
            match reason.filter(|r| !r.trim().is_empty()) {
                Some(r) => err.detail(r),
                None => err,
            }
        }
        _ => ApiError::forbidden("account_pending"),
    }
}

pub struct AuthUser(pub Actor);

impl FromRequestParts<AppState> for AuthUser {
    type Rejection = ApiError;

    async fn from_request_parts(parts: &mut Parts, state: &AppState) -> Result<Self, ApiError> {
        match authenticate(parts, state).await? {
            (actor, Gate::Active) => Ok(AuthUser(actor)),
            (_, gate) => Err(gate_error(gate)),
        }
    }
}

pub struct SnapshotUser(pub Actor);

impl FromRequestParts<AppState> for SnapshotUser {
    type Rejection = ApiError;

    async fn from_request_parts(parts: &mut Parts, state: &AppState) -> Result<Self, ApiError> {
        let personal = parts
            .headers
            .get(AUTHORIZATION)
            .and_then(|v| v.to_str().ok())
            .and_then(|h| h.strip_prefix("Bearer "))
            .filter(|t| t.starts_with(super::pat::PREFIX));
        if let Some(token) = personal {
            return super::pat::authenticate(state, token)
                .await
                .map(SnapshotUser);
        }
        AuthUser::from_request_parts(parts, state)
            .await
            .map(|AuthUser(a)| SnapshotUser(a))
    }
}

pub struct MeUser(pub Actor);

impl FromRequestParts<AppState> for MeUser {
    type Rejection = ApiError;

    async fn from_request_parts(parts: &mut Parts, state: &AppState) -> Result<Self, ApiError> {
        match authenticate(parts, state).await? {
            (_, Gate::Deletion) => Err(gate_error(Gate::Deletion)),
            (actor, _) => Ok(MeUser(actor)),
        }
    }
}

pub struct GraceUser(pub Actor);

impl FromRequestParts<AppState> for GraceUser {
    type Rejection = ApiError;

    async fn from_request_parts(parts: &mut Parts, state: &AppState) -> Result<Self, ApiError> {
        authenticate(parts, state).await.map(|(a, _)| GraceUser(a))
    }
}

pub struct MaybeAuth(pub Option<Actor>);

impl FromRequestParts<AppState> for MaybeAuth {
    type Rejection = ApiError;

    async fn from_request_parts(parts: &mut Parts, state: &AppState) -> Result<Self, ApiError> {
        if parts.headers.get(AUTHORIZATION).is_none() {
            return Ok(MaybeAuth(None));
        }
        match authenticate(parts, state).await? {
            (actor, Gate::Active) => Ok(MaybeAuth(Some(actor))),
            _ => Ok(MaybeAuth(None)),
        }
    }
}

pub struct ClientIp(pub String);

impl FromRequestParts<AppState> for ClientIp {
    type Rejection = ApiError;

    async fn from_request_parts(parts: &mut Parts, state: &AppState) -> Result<Self, ApiError> {
        let peer = ConnectInfo::<SocketAddr>::from_request_parts(parts, state)
            .await
            .ok()
            .map(|c| c.0.ip());
        let policy = &state.client_ip_policy;
        let forwarded: Vec<&str> = parts
            .headers
            .get_all("x-forwarded-for")
            .iter()
            .filter_map(|v| v.to_str().ok())
            .collect();
        let client_header = policy
            .header()
            .and_then(|h| parts.headers.get(h))
            .and_then(|v| v.to_str().ok());
        let ip = resolve_client(policy, peer, &forwarded, client_header)
            .map_or_else(|| "unknown".to_string(), |ip| ip.to_string());
        tracing::debug!(client = %ip, "client address resolved");
        Ok(ClientIp(ip))
    }
}

pub struct ApiJson<T>(pub T);

pub fn serde_errors(e: &serde_json::Error) -> Vec<FieldError> {
    let msg = e.to_string();
    let field = msg
        .strip_prefix("missing field `")
        .and_then(|r| r.split('`').next())
        .unwrap_or("body");
    vec![FieldError::new(
        field,
        msg.split(" at line").next().unwrap_or(&msg),
    )]
}

impl<T: DeserializeOwned> FromRequest<AppState> for ApiJson<T> {
    type Rejection = ApiError;

    async fn from_request(req: Request, state: &AppState) -> Result<Self, ApiError> {
        let bytes = Bytes::from_request(req, state)
            .await
            .map_err(|_| ApiError::too_large())?;
        serde_json::from_slice(&bytes)
            .map(ApiJson)
            .map_err(|e| ApiError::validation(serde_errors(&e)))
    }
}
