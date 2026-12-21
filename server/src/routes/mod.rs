pub mod admin;
pub mod community;
pub mod me;
pub mod nests;
pub mod observations;
pub mod photos;
pub mod system;
pub mod util;

use crate::app::AppState;
use axum::Router;
use axum::extract::DefaultBodyLimit;
use axum::routing::{get, post, put};
use tower_http::compression::CompressionLayer;
use tower_http::cors::{Any, CorsLayer};
use tower_http::trace::TraceLayer;

pub fn api(state: &AppState) -> Router<AppState> {
    let _ = state;
    Router::new()
        .route("/health", get(system::health))
        .route("/reference", get(system::reference))
        .route("/auth/register", post(crate::auth::register))
        .route("/auth/login", post(crate::auth::login))
        .route("/auth/refresh", post(crate::auth::refresh))
        .route("/auth/logout", post(crate::auth::logout))
        .route("/me", get(me::get).patch(me::patch).delete(me::delete))
        .route("/me/password", post(me::change_password))
        .route(
            "/me/consents",
            get(me::list_consents).post(me::give_consent),
        )
        .route("/me/export", get(me::export))
        .route(
            "/observations",
            get(observations::list).post(observations::create),
        )
        .route(
            "/observations/{id}",
            get(observations::get)
                .put(observations::put)
                .delete(observations::delete),
        )
        .route(
            "/observations/{id}/vote",
            put(community::vote).delete(community::unvote),
        )
        .route(
            "/photos",
            post(photos::upload).layer(DefaultBodyLimit::max(16 * 1024 * 1024)),
        )
        .route("/photos/{id}", get(photos::get).delete(photos::delete))
        .route("/nests", get(nests::list).post(nests::create))
        .route(
            "/nests/{id}",
            get(nests::get).put(nests::put).delete(nests::delete),
        )
        .route("/nests/{id}/status", post(nests::transition))
        .route(
            "/nests/{id}/visits",
            get(nests::list_visits).post(nests::create_visit),
        )
        .route(
            "/nest-visits/{id}",
            put(nests::put_visit).delete(nests::delete_visit),
        )
        .route(
            "/nests/{id}/chicks",
            get(nests::list_chicks).post(nests::create_chick),
        )
        .route(
            "/nest-chicks/{id}",
            put(nests::put_chick).delete(nests::delete_chick),
        )
        .route("/sync/pull", get(crate::sync::pull))
        .route("/sync/push", post(crate::sync::push))
        .route("/users/{id}", get(community::get_user))
        .route(
            "/users/{id}/endorsement",
            put(community::endorse).delete(community::unendorse),
        )
        .route(
            "/sectors",
            get(admin::list_sectors).post(admin::create_sector),
        )
        .route(
            "/sectors/{id}",
            put(admin::put_sector).delete(admin::delete_sector),
        )
        .route("/admin/users/{id}/role", put(admin::set_role))
        .route("/admin/audit", get(admin::list_audit))
        .merge(crate::stats::router())
        .merge(crate::exports::router())
}

pub fn app(state: AppState) -> Router {
    let mut router = Router::new()
        .nest("/api/v1", api(&state))
        .merge(crate::snapshot::router())
        .fallback(fallback)
        .layer(CompressionLayer::new())
        .layer(TraceLayer::new_for_http());
    let origins = &state.config.cors_origins;
    if !origins.is_empty() {
        let layer = CorsLayer::new()
            .allow_methods(Any)
            .allow_headers(Any)
            .expose_headers([
                axum::http::header::RETRY_AFTER,
                axum::http::header::CONTENT_DISPOSITION,
            ]);
        let layer = if origins.iter().any(|o| o == "*") {
            layer.allow_origin(Any)
        } else {
            layer.allow_origin(
                origins
                    .iter()
                    .filter_map(|o| o.trim().parse::<axum::http::HeaderValue>().ok())
                    .collect::<Vec<_>>(),
            )
        };
        router = router.layer(layer);
    }
    router.with_state(state)
}

async fn fallback() -> crate::error::ApiError {
    crate::error::ApiError::not_found()
}
