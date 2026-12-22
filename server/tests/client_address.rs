mod common;

use axum::http::{Method, StatusCode};
use common::TestApp;
use serde_json::json;
use std::sync::atomic::{AtomicUsize, Ordering};

static NEXT: AtomicUsize = AtomicUsize::new(0);

async fn login(app: &TestApp, headers: &[(&str, &str)]) -> StatusCode {
    let n = NEXT.fetch_add(1, Ordering::Relaxed);
    app.send_h(
        Method::POST,
        "/api/v1/auth/login",
        headers,
        Some(json!({"login": format!("x_unknown_{n}"), "password": "wrong-password-1"})),
    )
    .await
    .0
}

async fn exhaust(app: &TestApp, headers: &[(&str, &str)], times: usize) {
    for _ in 0..times {
        assert_eq!(login(app, headers).await, StatusCode::UNAUTHORIZED);
    }
    assert_eq!(login(app, headers).await, StatusCode::TOO_MANY_REQUESTS);
}

const TUNNEL_ARGS: [&str; 6] = [
    "--auth-rate-limit-per-min",
    "2",
    "--trusted-proxies",
    "127.0.0.0/8,192.0.2.10",
    "--client-ip-header",
    "CF-Connecting-IP",
];

#[tokio::test]
async fn visitors_behind_a_trusted_tunnel_get_separate_buckets() {
    let app = TestApp::with_args(&TUNNEL_ARGS).await;
    let alice = [
        ("x-forwarded-for", "192.0.2.10"),
        ("cf-connecting-ip", "203.0.113.7"),
    ];
    let bob = [
        ("x-forwarded-for", "192.0.2.10"),
        ("cf-connecting-ip", "203.0.113.8"),
    ];
    exhaust(&app, &alice, 2).await;
    assert_eq!(login(&app, &bob).await, StatusCode::UNAUTHORIZED);
    assert_eq!(login(&app, &bob).await, StatusCode::UNAUTHORIZED);
    assert_eq!(login(&app, &bob).await, StatusCode::TOO_MANY_REQUESTS);
    assert_eq!(login(&app, &alice).await, StatusCode::TOO_MANY_REQUESTS);
}

#[tokio::test]
async fn a_forged_client_header_on_the_direct_path_does_not_escape_the_bucket() {
    let app = TestApp::with_args(&TUNNEL_ARGS).await;
    let first = [
        ("x-forwarded-for", "203.0.113.50"),
        ("cf-connecting-ip", "203.0.113.1"),
    ];
    exhaust(&app, &first, 2).await;
    for forged in ["203.0.113.2", "203.0.113.3", "2001:db8::1"] {
        let again = [
            ("x-forwarded-for", "203.0.113.50"),
            ("cf-connecting-ip", forged),
        ];
        assert_eq!(login(&app, &again).await, StatusCode::TOO_MANY_REQUESTS);
    }
    let other_visitor = [("x-forwarded-for", "203.0.113.51")];
    assert_eq!(login(&app, &other_visitor).await, StatusCode::UNAUTHORIZED);
}

#[tokio::test]
async fn an_untrusted_peer_cannot_escape_its_bucket_with_headers() {
    let app = TestApp::with_args(&[
        "--auth-rate-limit-per-min",
        "2",
        "--trusted-proxies",
        "192.0.2.0/24",
        "--client-ip-header",
        "CF-Connecting-IP",
    ])
    .await;
    exhaust(&app, &[], 2).await;
    for (i, ip) in ["203.0.113.9", "192.0.2.10", "2001:db8::5"]
        .iter()
        .enumerate()
    {
        let spoof = [
            ("x-forwarded-for", *ip),
            (
                "cf-connecting-ip",
                ["198.51.100.1", "198.51.100.2", "198.51.100.3"][i],
            ),
        ];
        assert_eq!(login(&app, &spoof).await, StatusCode::TOO_MANY_REQUESTS);
    }
}

#[tokio::test]
async fn with_nothing_trusted_every_request_shares_the_peer_bucket() {
    let app = TestApp::with_args(&["--auth-rate-limit-per-min", "2"]).await;
    exhaust(&app, &[("x-forwarded-for", "203.0.113.7")], 2).await;
    assert_eq!(
        login(&app, &[("x-forwarded-for", "203.0.113.8")]).await,
        StatusCode::TOO_MANY_REQUESTS
    );
}

#[tokio::test]
async fn ipv6_visitors_in_one_slash_64_share_a_bucket() {
    let app = TestApp::with_args(&[
        "--auth-rate-limit-per-min",
        "2",
        "--trusted-proxies",
        "127.0.0.0/8",
    ])
    .await;
    exhaust(&app, &[("x-forwarded-for", "2001:db8:1:2::1")], 2).await;
    assert_eq!(
        login(&app, &[("x-forwarded-for", "2001:db8:1:2:ffff::9")]).await,
        StatusCode::TOO_MANY_REQUESTS
    );
    assert_eq!(
        login(&app, &[("x-forwarded-for", "2001:db8:1:3::1")]).await,
        StatusCode::UNAUTHORIZED
    );
}

#[tokio::test]
async fn refresh_uses_the_resolved_address() {
    let app = TestApp::with_args(&[
        "--auth-rate-limit-per-min",
        "1",
        "--trusted-proxies",
        "127.0.0.0/8",
    ])
    .await;
    let call = |ip: &'static str| {
        let app = &app;
        async move {
            app.send_h(
                Method::POST,
                "/api/v1/auth/refresh",
                &[("x-forwarded-for", ip)],
                Some(json!({})),
            )
            .await
            .0
        }
    };
    for _ in 0..6 {
        assert_ne!(call("203.0.113.7").await, StatusCode::TOO_MANY_REQUESTS);
    }
    assert_eq!(call("203.0.113.7").await, StatusCode::TOO_MANY_REQUESTS);
    assert_ne!(call("203.0.113.8").await, StatusCode::TOO_MANY_REQUESTS);
}

#[tokio::test]
async fn serve_rejects_invalid_proxy_settings() {
    for args in [
        vec!["--trusted-proxies", "not-a-cidr"],
        vec!["--client-ip-header", "bad header"],
    ] {
        let app = TestApp::with_args(&args).await;
        assert!(app.state.config.validate_for_serve().is_err(), "{args:?}");
    }
}
