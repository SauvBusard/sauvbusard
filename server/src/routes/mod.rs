pub mod admin;
pub mod admin_reports;
pub mod admin_system;
pub mod admin_territory;
pub mod admin_users;
pub mod batch;
pub mod community;
pub mod drain;
pub mod field_days;
pub mod history;
pub mod me;
pub mod media;
pub mod media_common;
pub mod membership_card;
pub mod nests;
pub mod notifications;
pub mod observations;
pub mod photos;
pub mod push_devices;
pub mod reports;
pub mod search;
pub mod sector_zone;
pub mod security;
pub mod system;
pub mod tokens;
pub mod trash;
pub mod util;
pub mod videos;
pub mod views;

use crate::app::AppState;
use crate::moderation::guard::{guard_photo, guard_video, terms_gate};
use axum::Router;
use axum::extract::DefaultBodyLimit;
use axum::http::{HeaderValue, Method, header};
use axum::middleware::from_fn_with_state;
use axum::routing::{get, post, put};
use tower_http::compression::CompressionLayer;
use tower_http::cors::{Any, CorsLayer};
use tower_http::trace::TraceLayer;

pub fn api(state: &AppState) -> Router<AppState> {
    let gate = from_fn_with_state(state.clone(), terms_gate);
    let photo_guard = from_fn_with_state(state.clone(), guard_photo);
    let video_guard = from_fn_with_state(state.clone(), guard_video);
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
        .route(
            "/me/membership-card",
            get(membership_card::get_mine)
                .put(membership_card::put_mine)
                .layer(DefaultBodyLimit::max(2 * 1024 * 1024)),
        )
        .route("/me/password", post(me::change_password))
        .route("/me/registration", post(me::resubmit))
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
        .route("/me/sessions", get(crate::auth::session::list))
        .route("/me/tokens", get(tokens::list).post(tokens::create))
        .route("/me/tokens/{id}", axum::routing::delete(tokens::revoke))
        .route(
            "/me/push-devices",
            get(push_devices::list).post(push_devices::register),
        )
        .route("/me/push-devices/test", post(push_devices::test))
        .route(
            "/me/notification-preferences",
            get(notifications::get_preferences).patch(notifications::patch_preferences),
        )
        .route("/me/notifications", get(notifications::list_mine))
        .route("/me/notifications/{id}", get(notifications::get_mine))
        .route(
            "/admin/notifications",
            get(notifications::admin_list).post(notifications::admin_send),
        )
        .route(
            "/admin/notifications/preview",
            post(notifications::admin_preview),
        )
        .route("/admin/push/status", get(notifications::push_status))
        .route(
            "/me/push-devices/{id}",
            axum::routing::delete(push_devices::remove),
        )
        .route(
            "/me/sessions/{id}",
            axum::routing::delete(crate::auth::session::revoke),
        )
        .route(
            "/me/trash",
            get(trash::my_trash).delete(trash::empty_my_trash),
        )
        .route("/trash/{type}/{id}/restore", post(trash::restore))
        .route("/trash/{type}/{id}", axum::routing::delete(trash::purge))
        .route("/admin/trash", get(trash::admin_trash))
        .route("/admin/summary", get(admin_system::summary))
        .route("/admin/storage", get(admin_system::storage))
        .route(
            "/admin/snapshot/refresh",
            post(admin_system::refresh_snapshot),
        )
        .route("/admin/health", get(admin_system::health))
        .route("/admin/events", get(admin_system::events))
        .route(
            "/admin/territory",
            get(admin_territory::get).put(admin_territory::put),
        )
        .route("/admin/users", get(admin_users::list))
        .route("/admin/users/bulk", post(admin_users::bulk))
        .route(
            "/admin/users/{id}",
            get(admin_users::get).delete(admin_users::delete),
        )
        .route(
            "/admin/users/{id}/membership-card",
            get(membership_card::admin_get),
        )
        .route(
            "/admin/users/{id}/membership-card/verify",
            post(membership_card::admin_verify),
        )
        .route(
            "/admin/users/{id}/membership-card/request",
            post(membership_card::admin_request),
        )
        .route("/admin/users/{id}/status", put(admin_users::set_status))
        .route("/admin/users/{id}/staff", put(admin_users::set_staff))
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
            get(observations::list).merge(post(observations::create).route_layer(gate.clone())),
        )
        .route(
            "/observations/{id}",
            get(observations::get)
                .merge(put(observations::put).route_layer(gate.clone()))
                .delete(observations::delete),
        )
        .route(
            "/observations/{id}/vote",
            put(community::vote).delete(community::unvote),
        )
        .route(
            "/photos",
            post(photos::upload)
                .layer(DefaultBodyLimit::max(2 * 1024 * 1024))
                .route_layer(gate.clone()),
        )
        .route(
            "/photos/{id}",
            get(photos::get)
                .route_layer(photo_guard)
                .delete(photos::delete),
        )
        .route(
            "/videos",
            post(videos::create)
                .layer(DefaultBodyLimit::max(1024 * 1024))
                .route_layer(gate.clone()),
        )
        .route(
            "/videos/{id}",
            get(videos::get)
                .route_layer(video_guard.clone())
                .delete(videos::delete),
        )
        .route(
            "/videos/{id}/content",
            put(videos::put_content)
                .layer(DefaultBodyLimit::max(
                    crate::media::VIDEO_CHUNK_BYTES + 1024,
                ))
                .get(videos::stream),
        )
        .route(
            "/videos/{id}/poster",
            get(videos::poster).route_layer(video_guard),
        )
        .route(
            "/nests",
            get(nests::list).merge(post(nests::create).route_layer(gate.clone())),
        )
        .route(
            "/nests/{id}",
            get(nests::get)
                .merge(put(nests::put).route_layer(gate.clone()))
                .delete(nests::delete),
        )
        .route(
            "/nests/{id}/status",
            post(nests::transition).route_layer(gate.clone()),
        )
        .route(
            "/nests/{id}/visits",
            get(nests::list_visits).merge(post(nests::create_visit).route_layer(gate.clone())),
        )
        .route(
            "/nest-visits/{id}",
            put(nests::put_visit)
                .route_layer(gate.clone())
                .delete(nests::delete_visit),
        )
        .route(
            "/nests/{id}/chicks",
            get(nests::list_chicks).merge(post(nests::create_chick).route_layer(gate.clone())),
        )
        .route(
            "/nest-chicks/{id}",
            put(nests::put_chick)
                .route_layer(gate.clone())
                .delete(nests::delete_chick),
        )
        .route(
            "/field-days",
            get(field_days::list).merge(post(field_days::create).route_layer(gate.clone())),
        )
        .route("/field-days/points", get(field_days::points))
        .route(
            "/field-days/{id}",
            get(field_days::get)
                .merge(put(field_days::put).route_layer(gate.clone()))
                .delete(field_days::delete),
        )
        .route("/sync/pull", get(crate::sync::pull))
        .route(
            "/sync/push",
            post(crate::sync::push).route_layer(gate.clone()),
        )
        .route("/batch", post(batch::batch).route_layer(gate.clone()))
        .route("/search", get(search::search))
        .route("/media", get(media::list))
        .route("/me/views", get(views::list))
        .route("/me/views/{id}", put(views::put).delete(views::delete))
        .route("/reports", post(reports::create).route_layer(gate))
        .route("/me/reports", get(reports::list_mine))
        .route("/me/blocks", get(reports::list_blocks))
        .route(
            "/me/blocks/{user_id}",
            put(reports::block).delete(reports::unblock),
        )
        .route("/me/terms", post(reports::accept_terms))
        .route("/admin/reports", get(admin_reports::list))
        .route("/admin/reports/resolve", post(admin_reports::resolve))
        .route("/users/{id}", get(community::get_user))
        .route(
            "/users/{id}/endorsement",
            put(community::endorse).delete(community::unendorse),
        )
        .route(
            "/sectors",
            get(admin::list_sectors).post(admin::create_sector),
        )
        .route("/sectors/preview", post(sector_zone::preview))
        .route("/sectors/departements", get(sector_zone::departements))
        .route("/sectors/communes", get(sector_zone::commune_search))
        .route(
            "/sectors/{id}",
            put(admin::put_sector).delete(admin::delete_sector),
        )
        .route("/admin/users/{id}/role", put(admin::set_role))
        .route("/admin/audit", get(admin::list_audit))
        .merge(crate::stats::router())
        .merge(crate::exports::router())
        .merge(history::routes())
}

pub fn app(state: AppState) -> Router {
    let mut router = Router::new()
        .nest(
            "/api/v1",
            api(&state)
                .layer(from_fn_with_state(state.clone(), crate::auth::pat::gate))
                .layer(axum::middleware::from_fn(drain::drain_unread_body))
                .layer(axum::middleware::map_response(security_headers)),
        )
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
        axum::http::header::ETAG,
        axum::http::header::CONTENT_LENGTH,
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
                    header::IF_MATCH,
                    header::IF_NONE_MATCH,
                    header::IF_RANGE,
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

async fn security_headers(mut res: axum::response::Response) -> axum::response::Response {
    let h = res.headers_mut();
    h.insert(
        header::X_CONTENT_TYPE_OPTIONS,
        HeaderValue::from_static("nosniff"),
    );
    h.insert(header::X_FRAME_OPTIONS, HeaderValue::from_static("DENY"));
    h.insert(
        header::STRICT_TRANSPORT_SECURITY,
        HeaderValue::from_static("max-age=31536000"),
    );
    h.insert(
        header::REFERRER_POLICY,
        HeaderValue::from_static("no-referrer"),
    );
    h.insert(
        header::CONTENT_SECURITY_POLICY,
        HeaderValue::from_static("default-src 'none'; frame-ancestors 'none'; sandbox"),
    );
    h.entry(header::CACHE_CONTROL)
        .or_insert(HeaderValue::from_static("no-store"));
    res
}

async fn fallback() -> crate::error::ApiError {
    crate::error::ApiError::not_found()
}
