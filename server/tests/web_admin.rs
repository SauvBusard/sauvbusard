mod common;

use axum::http::{Method, StatusCode};
use chrono::Duration;
use common::*;
use serde_json::Value;

const SALT: &str = "fixture-snapshot-salt-0000";

async fn app() -> TestApp {
    let dir = std::env::temp_dir().join(format!("sb-web-admin-{}", uuid_like()));
    let app = TestApp::with_args(&[
        "--snapshot-salt",
        SALT,
        "--snapshot-dir",
        dir.to_str().unwrap(),
    ])
    .await;
    app.seed().await;
    app
}

fn uuid_like() -> String {
    use std::sync::atomic::{AtomicU64, Ordering};
    static N: AtomicU64 = AtomicU64::new(0);
    format!(
        "{}-{}",
        std::process::id(),
        N.fetch_add(1, Ordering::Relaxed)
    )
}

async fn refresh(app: &TestApp, token: &str) -> (StatusCode, axum::http::HeaderMap, Value) {
    app.bearer(Method::POST, "/admin/snapshot/refresh", token, None)
        .await
}

#[tokio::test]
async fn an_admin_refresh_rebuilds_the_snapshot_and_is_audited() {
    let app = app().await;
    let (s, _, v) = refresh(&app, &app.token(ADMIN)).await;
    assert_eq!(s, StatusCode::OK, "{v}");
    assert!(v["files"].is_array() || v["files"].is_object());
    assert!(app.state.config.snapshot_dir.join("manifest.json").exists());
    let on_disk: Value = serde_json::from_slice(
        &std::fs::read(app.state.config.snapshot_dir.join("manifest.json")).unwrap(),
    )
    .unwrap();
    assert_eq!(on_disk, v);
    assert_eq!(
        app.count("SELECT COUNT(*) FROM admin_events WHERE action = 'snapshot_refreshed' AND actor_id = '01900000-0000-7000-8000-000000000001'").await,
        1
    );
    let (_, events) = app.get("/admin/events", ADMIN).await;
    assert!(events.to_string().contains("snapshot_refreshed"));
    assert!(!v.to_string().contains(SALT));
}

#[tokio::test]
async fn refresh_is_allowed_once_every_ten_minutes() {
    let app = app().await;
    let t = app.token(ADMIN);
    assert_eq!(refresh(&app, &t).await.0, StatusCode::OK);
    app.state.clock.advance(Duration::minutes(9));
    let (s, h, v) = refresh(&app, &t).await;
    assert_eq!(
        (s, v["code"].as_str()),
        (StatusCode::TOO_MANY_REQUESTS, Some("rate_limited"))
    );
    let wait: i64 = h["retry-after"].to_str().unwrap().parse().unwrap();
    assert!((1..=60).contains(&wait), "{wait}");
    assert_eq!(
        app.count("SELECT COUNT(*) FROM admin_events WHERE action = 'snapshot_refreshed'")
            .await,
        1
    );
    app.state.clock.advance(Duration::minutes(1));
    assert_eq!(refresh(&app, &t).await.0, StatusCode::OK);
    assert_eq!(
        app.count("SELECT COUNT(*) FROM admin_events WHERE action = 'snapshot_refreshed'")
            .await,
        2
    );
}

#[tokio::test]
async fn only_an_admin_with_a_second_factor_may_refresh() {
    let app = app().await;
    for user in [ALICE, COORD] {
        let (s, _, v) = refresh(&app, &app.token(user)).await;
        assert_eq!(
            (s, v["code"].as_str()),
            (StatusCode::FORBIDDEN, Some("forbidden")),
            "{user}"
        );
    }
    let (s, _, v) = refresh(&app, &app.token_without_mfa(ADMIN)).await;
    assert_eq!(s, StatusCode::FORBIDDEN, "{v}");
    let (s, _, _) = app
        .send(Method::POST, "/api/v1/admin/snapshot/refresh", None, None)
        .await;
    assert_eq!(s, StatusCode::UNAUTHORIZED);
    assert_eq!(
        app.count("SELECT COUNT(*) FROM admin_events WHERE action = 'snapshot_refreshed'")
            .await,
        0
    );
    assert!(!app.state.config.snapshot_dir.join("manifest.json").exists());
}

#[tokio::test]
async fn refresh_needs_a_configured_salt_and_does_not_consume_the_quota() {
    let app = TestApp::seeded().await;
    let (s, _, v) = refresh(&app, &app.token(ADMIN)).await;
    assert_eq!(
        (s, v["code"].as_str()),
        (StatusCode::SERVICE_UNAVAILABLE, Some("unavailable")),
        "{v}"
    );
    assert_eq!(
        app.count("SELECT COUNT(*) FROM admin_events WHERE action = 'snapshot_refreshed'")
            .await,
        0
    );
}
