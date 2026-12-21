use crate::app::AppState;
use crate::error::ApiError;
use axum::Router;
use axum::routing::get;
use std::path::Path;

async fn not_implemented() -> ApiError {
    ApiError::not_implemented()
}

pub fn router() -> Router<AppState> {
    Router::new().route("/snapshot/{*path}", get(not_implemented))
}

pub async fn generate(_out: &Path) -> Result<(), String> {
    Err("snapshot generation is not implemented yet".into())
}
