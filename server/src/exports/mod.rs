use crate::app::AppState;
use crate::error::ApiError;
use axum::Router;
use axum::routing::get;

async fn not_implemented() -> ApiError {
    ApiError::not_implemented()
}

pub fn router() -> Router<AppState> {
    Router::new().route("/exports/{*path}", get(not_implemented))
}
