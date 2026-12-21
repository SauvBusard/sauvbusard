pub mod admin;
pub mod admin_system;
pub mod admin_users;
pub mod community;
pub mod me;
pub mod media_common;
pub mod nests;
pub mod observations;
pub mod photos;
pub mod security;
pub mod system;
pub mod trash;
pub mod util;
pub mod videos;

use crate::app::AppState;
use axum::Router;
use axum::extract::DefaultBodyLimit;
use axum::http::{HeaderValue, Method, header};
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
        .route("/auth/login/mfa", post(crate::auth::login_mfa))
        .route("/auth/recover", post(crate::auth::recover))
        .route("/auth/refresh", post(crate::auth::refresh))
        .route("/auth/logout", post(crate::auth::logout))
        .route("/me", get(me::get).patch(me::patch).delete(me::delete))
        .route("/me/password", post(me::change_password))
        .route(
            "/me/consents",
            get(me::list_consents).post(me::give_consent),
        )
        .route("/me/export", get(me::export))
        .route("/me/deletion/cancel", post(security::cancel_deletion))
        .route("/me/deletion/confirm", post(security::confirm_deletion))
        .route("/me/recovery-codes", post(security::regenerate_codes))
        .route("/me/2fa/setup", post(security::setup_totp))
        .route("/me/2fa/enable", post(security::enable_totp))
        .route("/me/2fa/disable", post(security::disable_totp))
        .route("/me/security-events", get(security::security_events))
        .route(
            "/me/trash",
            get(trash::my_trash).delete(trash::empty_my_trash),
        )
        .route("/trash/{type}/{id}/restore", post(trash::restore))
        .route("/trash/{type}/{id}", axum::routing::delete(trash::purge))
        .route("/admin/trash", get(trash::admin_trash))
        .route("/admin/summary", get(admin_system::summary))
        .route("/admin/storage", get(admin_system::storage))
        .route("/admin/health", get(admin_system::health))
        .route("/admin/events", get(admin_system::events))
        .route("/admin/users", get(admin_users::list))
        .route("/admin/users/bulk", post(admin_users::bulk))
        .route(
            "/admin/users/{id}",
            get(admin_users::get).delete(admin_users::delete),
        )
        .route("/admin/users/{id}/status", put(admin_users::set_status))
        .route(
            "/admin/users/{id}/reset-code",
            post(admin_users::reset_code),
        )
        .route(
            "/admin/users/{id}/2fa",
            axum::routing::delete(admin_users::reset_2fa),
        )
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
            post(photos::upload).layer(DefaultBodyLimit::max(2 * 1024 * 1024)),
        )
        .route("/photos/{id}", get(photos::get).delete(photos::delete))
        .route(
            "/videos",
            post(videos::create).layer(DefaultBodyLimit::max(1024 * 1024)),
        )
        .route("/videos/{id}", get(videos::get).delete(videos::delete))
        .route(
            "/videos/{id}/content",
            put(videos::put_content)
                .layer(DefaultBodyLimit::max(
                    crate::media::VIDEO_CHUNK_BYTES + 1024,
                ))
                .get(videos::stream),
        )
        .route("/videos/{id}/poster", get(videos::poster))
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
    let origins: Vec<String> = state
        .config
        .cors_origins
        .iter()
        .map(|o| o.trim().to_string())
        .filter(|o| !o.is_empty())
        .collect();
    let exposed = [
        axum::http::header::RETRY_AFTER,
        axum::http::header::CONTENT_DISPOSITION,
        axum::http::header::CONTENT_RANGE,
        axum::http::header::ACCEPT_RANGES,
        header::HeaderName::from_static("upload-offset"),
    ];
    if origins.iter().any(|o| o == "*") {
        router = router.layer(
            CorsLayer::new()
                .allow_methods(Any)
                .allow_headers(Any)
                .allow_origin(Any)
                .expose_headers(exposed),
        );
    } else if !origins.is_empty() {
        router = router.layer(
            CorsLayer::new()
                .allow_methods([
                    Method::GET,
                    Method::POST,
                    Method::PUT,
                    Method::PATCH,
                    Method::DELETE,
                    Method::OPTIONS,
                ])
                .allow_headers([
                    header::AUTHORIZATION,
                    header::CONTENT_TYPE,
                    header::CONTENT_RANGE,
                    header::RANGE,
                    header::HeaderName::from_static("x-requested-with"),
                ])
                .allow_origin(
                    origins
                        .iter()
                        .filter_map(|o| o.parse::<HeaderValue>().ok())
                        .collect::<Vec<_>>(),
                )
                .allow_credentials(true)
                .expose_headers(exposed),
        );
    }
    router.with_state(state)
}

async fn fallback() -> crate::error::ApiError {
    crate::error::ApiError::not_found()
}
