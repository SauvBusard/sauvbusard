mod common;

use axum::http::{HeaderMap, Method, StatusCode, header};
use chrono::Duration;
use common::*;
use serde_json::{Value, json};

const ORIGIN: &str = "https://bird.example.test";

async fn web_app() -> TestApp {
    let app = TestApp::with_args(&["--cors-origins", ORIGIN, "--web-session-ttl-h", "12"]).await;
    app.seed().await;
    app
}

fn web_headers() -> Vec<(&'static str, &'static str)> {
    vec![("origin", ORIGIN), ("x-requested-with", "sauvbusard")]
}

async fn web_login(app: &TestApp, login: &str) -> (StatusCode, HeaderMap, Value) {
    app.send_h(
        Method::POST,
        "/api/v1/auth/login",
        &web_headers(),
        Some(json!({"login": login, "password": PASSWORD, "session": "web"})),
    )
    .await
}

fn cookie_value(h: &HeaderMap) -> String {
    let raw = h[header::SET_COOKIE].to_str().unwrap();
    raw.split(';')
        .next()
        .unwrap()
        .split_once('=')
        .unwrap()
        .1
        .to_string()
}

fn max_age(h: &HeaderMap) -> i64 {
    let raw = h[header::SET_COOKIE].to_str().unwrap();
    raw.split("; ")
        .find_map(|p| p.strip_prefix("Max-Age="))
        .unwrap()
        .parse()
        .unwrap()
}

async fn refresh(app: &TestApp, headers: &[(&str, &str)]) -> (StatusCode, HeaderMap, Value) {
    app.send_h(Method::POST, "/api/v1/auth/refresh", headers, None)
        .await
}

#[tokio::test]
async fn web_login_sets_a_strict_http_only_cookie_and_no_refresh_token_in_the_body() {
    let app = web_app().await;
    let (s, h, v) = web_login(&app, "alice_test").await;
    assert_eq!(s, StatusCode::OK);
    assert_eq!(v["refresh_token"], Value::Null);
    assert!(v["access_token"].is_string());
    let raw = h[header::SET_COOKIE].to_str().unwrap();
    assert!(raw.starts_with("sb_refresh="));
    for attr in ["HttpOnly", "Secure", "SameSite=Strict", "Path=/api/v1/auth"] {
        assert!(raw.contains(attr), "{attr} in {raw}");
    }
    assert!((12 * 3600 - 2..=12 * 3600).contains(&max_age(&h)));
}

#[tokio::test]
async fn web_login_requires_the_csrf_header() {
    let app = web_app().await;
    let (s, _, v) = app
        .send_h(
            Method::POST,
            "/api/v1/auth/login",
            &[("origin", ORIGIN)],
            Some(json!({"login": "alice_test", "password": PASSWORD, "session": "web"})),
        )
        .await;
    assert_eq!(
        (s, v["code"].as_str()),
        (StatusCode::FORBIDDEN, Some("forbidden"))
    );
}

#[tokio::test]
async fn cookie_refresh_needs_header_and_allowed_origin() {
    let app = web_app().await;
    let (_, h, _) = web_login(&app, "alice_test").await;
    let cookie = format!("sb_refresh={}", cookie_value(&h));

    let (s, _, _) = refresh(&app, &[("cookie", &cookie), ("origin", ORIGIN)]).await;
    assert_eq!(s, StatusCode::FORBIDDEN);
    let (s, _, _) = refresh(
        &app,
        &[
            ("cookie", &cookie),
            ("x-requested-with", "sauvbusard"),
            ("origin", "https://evil.example.test"),
        ],
    )
    .await;
    assert_eq!(s, StatusCode::FORBIDDEN);
    let (s, _, _) = refresh(
        &app,
        &[("cookie", &cookie), ("x-requested-with", "sauvbusard")],
    )
    .await;
    assert_eq!(s, StatusCode::FORBIDDEN);

    let mut ok = web_headers();
    ok.push(("cookie", &cookie));
    let (s, h2, v) = refresh(&app, &ok).await;
    assert_eq!(s, StatusCode::OK);
    assert_eq!(v["refresh_token"], Value::Null);
    assert_ne!(cookie_value(&h2), cookie_value(&h));
    assert!(
        h2[header::SET_COOKIE]
            .to_str()
            .unwrap()
            .contains("HttpOnly")
    );
    app.state.clock.advance(Duration::seconds(11));
    let (s, _, v) = refresh(&app, &ok).await;
    assert_eq!(
        (s, v["code"].as_str()),
        (StatusCode::UNAUTHORIZED, Some("refresh_reused"))
    );
}

#[tokio::test]
async fn web_session_has_an_absolute_lifetime_that_rotation_does_not_extend() {
    let app = web_app().await;
    let (_, h, _) = web_login(&app, "alice_test").await;
    let mut current = cookie_value(&h);
    app.state.clock.advance(Duration::hours(5));
    for expected_left in [7 * 3600, 3600] {
        let cookie = format!("sb_refresh={current}");
        let mut hd = web_headers();
        hd.push(("cookie", &cookie));
        let (s, h2, _) = refresh(&app, &hd).await;
        assert_eq!(s, StatusCode::OK);
        let left = max_age(&h2);
        assert!(
            (expected_left - 5..=expected_left).contains(&left),
            "{left}"
        );
        current = cookie_value(&h2);
        app.state.clock.advance(Duration::hours(6));
    }
    let cookie = format!("sb_refresh={current}");
    let mut hd = web_headers();
    hd.push(("cookie", &cookie));
    app.state.clock.advance(Duration::hours(2));
    let (s, _, v) = refresh(&app, &hd).await;
    assert_eq!(
        (s, v["code"].as_str()),
        (StatusCode::UNAUTHORIZED, Some("refresh_invalid"))
    );
}

#[tokio::test]
async fn logout_clears_the_cookie_and_revokes_the_family() {
    let app = web_app().await;
    let (_, h, _) = web_login(&app, "alice_test").await;
    let cookie = format!("sb_refresh={}", cookie_value(&h));
    let mut hd = web_headers();
    hd.push(("cookie", &cookie));
    let (s, h2, _) = app
        .send_h(Method::POST, "/api/v1/auth/logout", &hd, None)
        .await;
    assert_eq!(s, StatusCode::NO_CONTENT);
    assert_eq!(max_age(&h2), 0);
    let (s, _, _) = refresh(&app, &hd).await;
    assert_eq!(s, StatusCode::UNAUTHORIZED);
    let (s, _, _) = app
        .send_h(
            Method::POST,
            "/api/v1/auth/logout",
            &[("cookie", &cookie)],
            None,
        )
        .await;
    assert_eq!(s, StatusCode::FORBIDDEN);
}

#[tokio::test]
async fn web_session_with_2fa_keeps_the_cookie_and_the_mfa_claim() {
    let app = web_app().await;
    let (s, _, v) = web_login(&app, "admin_test").await;
    assert_eq!(s, StatusCode::OK);
    assert_eq!(v["mfa_required"], true);
    let (s, h, v) = app
        .send_h(
            Method::POST,
            "/api/v1/auth/login/mfa",
            &web_headers(),
            Some(json!({"mfa_token": v["mfa_token"], "code": app.totp(TOTP_SECRET, 0)})),
        )
        .await;
    assert_eq!(s, StatusCode::OK);
    assert_eq!(v["refresh_token"], Value::Null);
    assert!(h.contains_key(header::SET_COOKIE));
    let access = v["access_token"].as_str().unwrap();
    let (s, _, _) = app.bearer(Method::GET, "/admin/audit", access, None).await;
    assert_eq!(s, StatusCode::OK);
    let cookie = format!("sb_refresh={}", cookie_value(&h));
    let mut hd = web_headers();
    hd.push(("cookie", &cookie));
    let (s, _, v) = refresh(&app, &hd).await;
    assert_eq!(s, StatusCode::OK);
    let (s, _, _) = app
        .bearer(
            Method::GET,
            "/admin/audit",
            v["access_token"].as_str().unwrap(),
            None,
        )
        .await;
    assert_eq!(s, StatusCode::OK);
}

#[tokio::test]
async fn the_cookie_alone_never_authenticates_other_routes() {
    let app = web_app().await;
    let (_, h, _) = web_login(&app, "alice_test").await;
    let cookie = format!("sb_refresh={}", cookie_value(&h));
    let (s, _, _) = app
        .send_h(
            Method::GET,
            "/api/v1/me",
            &[("cookie", &cookie), ("origin", ORIGIN)],
            None,
        )
        .await;
    assert_eq!(s, StatusCode::UNAUTHORIZED);
}

#[tokio::test]
async fn cors_allows_credentials_for_configured_origins_only() {
    let app = web_app().await;
    let (s, h, _) = app
        .send_h(
            Method::OPTIONS,
            "/api/v1/auth/refresh",
            &[
                ("origin", ORIGIN),
                ("access-control-request-method", "POST"),
                (
                    "access-control-request-headers",
                    "x-requested-with,content-type",
                ),
            ],
            None,
        )
        .await;
    assert!(s.is_success());
    assert_eq!(h["access-control-allow-origin"], ORIGIN);
    assert_eq!(h["access-control-allow-credentials"], "true");
    assert!(
        h["access-control-allow-headers"]
            .to_str()
            .unwrap()
            .contains("x-requested-with")
    );
    let (_, h, _) = app
        .send_h(
            Method::OPTIONS,
            "/api/v1/auth/refresh",
            &[
                ("origin", "https://evil.example.test"),
                ("access-control-request-method", "POST"),
            ],
            None,
        )
        .await;
    assert!(!h.contains_key("access-control-allow-origin"));
}

async fn remember_login(app: &TestApp, login: &str) -> (StatusCode, HeaderMap, Value) {
    app.send_h(
        Method::POST,
        "/api/v1/auth/login",
        &web_headers(),
        Some(json!({"login": login, "password": PASSWORD, "session": "web", "remember": true})),
    )
    .await
}

async fn default_web_app() -> TestApp {
    let app = TestApp::with_args(&["--cors-origins", ORIGIN]).await;
    app.seed().await;
    app
}

#[tokio::test]
async fn web_session_lasts_24_hours_by_default_without_an_idle_cut_off() {
    let app = default_web_app().await;
    let (_, h, _) = web_login(&app, "alice_test").await;
    assert!((24 * 3600 - 2..=24 * 3600).contains(&max_age(&h)));
    let mut current = cookie_value(&h);
    for _ in 0..2 {
        app.state.clock.advance(Duration::hours(10));
        let cookie = format!("sb_refresh={current}");
        let mut hd = web_headers();
        hd.push(("cookie", &cookie));
        let (s, h2, _) = refresh(&app, &hd).await;
        assert_eq!(s, StatusCode::OK);
        current = cookie_value(&h2);
    }
    app.state.clock.advance(Duration::hours(5));
    let cookie = format!("sb_refresh={current}");
    let mut hd = web_headers();
    hd.push(("cookie", &cookie));
    let (s, _, v) = refresh(&app, &hd).await;
    assert_eq!(
        (s, v["code"].as_str()),
        (StatusCode::UNAUTHORIZED, Some("refresh_invalid"))
    );
}

#[tokio::test]
async fn remember_me_keeps_a_rolling_30_day_session() {
    let app = default_web_app().await;
    let (s, h, v) = remember_login(&app, "alice_test").await;
    assert_eq!(s, StatusCode::OK);
    assert_eq!(v["refresh_token"], Value::Null);
    let thirty = 30 * 24 * 3600;
    assert!((thirty - 2..=thirty).contains(&max_age(&h)));
    let mut current = cookie_value(&h);
    for _ in 0..3 {
        app.state.clock.advance(Duration::days(20));
        let cookie = format!("sb_refresh={current}");
        let mut hd = web_headers();
        hd.push(("cookie", &cookie));
        let (s, h2, _) = refresh(&app, &hd).await;
        assert_eq!(s, StatusCode::OK);
        assert!((thirty - 5..=thirty).contains(&max_age(&h2)));
        current = cookie_value(&h2);
    }
    app.state.clock.advance(Duration::days(31));
    let cookie = format!("sb_refresh={current}");
    let mut hd = web_headers();
    hd.push(("cookie", &cookie));
    let (s, _, v) = refresh(&app, &hd).await;
    assert_eq!(
        (s, v["code"].as_str()),
        (StatusCode::UNAUTHORIZED, Some("refresh_invalid"))
    );
}

#[tokio::test]
async fn remember_me_is_ignored_for_app_sessions() {
    let app = default_web_app().await;
    let (s, _, v) = app
        .anon(
            Method::POST,
            "/auth/login",
            Some(json!({"login": "alice_test", "password": PASSWORD, "remember": true})),
        )
        .await;
    assert_eq!(s, StatusCode::OK);
    assert!(v["refresh_token"].is_string());
    let family: Option<String> = sqlx::query_scalar(
        "SELECT family_expires_at FROM refresh_tokens WHERE user_id = ? AND web = 0",
    )
    .bind(ALICE)
    .fetch_one(&app.state.pool)
    .await
    .unwrap();
    assert_eq!(family, None);
}

#[tokio::test]
async fn remember_me_survives_the_2fa_step() {
    let app = default_web_app().await;
    let (s, _, v) = remember_login(&app, "admin_test").await;
    assert_eq!((s, &v["mfa_required"]), (StatusCode::OK, &json!(true)));
    let (s, h, _) = app
        .send_h(
            Method::POST,
            "/api/v1/auth/login/mfa",
            &web_headers(),
            Some(json!({"mfa_token": v["mfa_token"], "code": app.totp(TOTP_SECRET, 0)})),
        )
        .await;
    assert_eq!(s, StatusCode::OK);
    let thirty = 30 * 24 * 3600;
    assert!((thirty - 2..=thirty).contains(&max_age(&h)));
    let family: Option<String> = sqlx::query_scalar(
        "SELECT family_expires_at FROM refresh_tokens WHERE user_id = ? AND web = 1",
    )
    .bind(ADMIN)
    .fetch_one(&app.state.pool)
    .await
    .unwrap();
    assert_eq!(family, None);
}
