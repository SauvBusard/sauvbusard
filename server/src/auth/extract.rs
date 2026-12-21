use crate::app::AppState;
use crate::domain::actor::{Actor, load_actor};
use crate::error::{ApiError, FieldError};
use axum::body::Bytes;
use axum::extract::{ConnectInfo, FromRequest, FromRequestParts, Request};
use axum::http::header::AUTHORIZATION;
use axum::http::request::Parts;
use serde::de::DeserializeOwned;
use std::net::SocketAddr;

pub struct AuthUser(pub Actor);

impl FromRequestParts<AppState> for AuthUser {
    type Rejection = ApiError;

    async fn from_request_parts(parts: &mut Parts, state: &AppState) -> Result<Self, ApiError> {
        let header = parts
            .headers
            .get(AUTHORIZATION)
            .and_then(|v| v.to_str().ok())
            .ok_or_else(|| ApiError::unauthorized("unauthorized"))?;
        let token = header
            .strip_prefix("Bearer ")
            .ok_or_else(|| ApiError::unauthorized("unauthorized"))?;
        let claims = super::token::verify_access(state.config.jwt_secret_bytes(), token).map_err(
            |e| match e {
                super::token::TokenError::Expired => ApiError::unauthorized("token_expired"),
                super::token::TokenError::Invalid => ApiError::unauthorized("unauthorized"),
            },
        )?;
        let mut conn = state.pool.acquire().await?;
        let actor = load_actor(&mut conn, &claims.sub)
            .await?
            .ok_or_else(|| ApiError::unauthorized("unauthorized"))?;
        Ok(AuthUser(actor))
    }
}

pub struct MaybeAuth(pub Option<Actor>);

impl FromRequestParts<AppState> for MaybeAuth {
    type Rejection = ApiError;

    async fn from_request_parts(parts: &mut Parts, state: &AppState) -> Result<Self, ApiError> {
        if parts.headers.get(AUTHORIZATION).is_none() {
            return Ok(MaybeAuth(None));
        }
        AuthUser::from_request_parts(parts, state)
            .await
            .map(|a| MaybeAuth(Some(a.0)))
    }
}

pub struct ClientIp(pub String);

impl FromRequestParts<AppState> for ClientIp {
    type Rejection = ApiError;

    async fn from_request_parts(parts: &mut Parts, state: &AppState) -> Result<Self, ApiError> {
        if state.config.trust_forwarded_for
            && let Some(ip) = parts
                .headers
                .get("x-forwarded-for")
                .and_then(|v| v.to_str().ok())
                .and_then(|v| v.split(',').next_back())
                .map(|s| s.trim().to_string())
                .filter(|s| !s.is_empty())
        {
            return Ok(ClientIp(ip));
        }
        let ip = parts
            .extensions
            .get::<ConnectInfo<SocketAddr>>()
            .map(|c| c.0.ip().to_string())
            .unwrap_or_else(|| "unknown".into());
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
