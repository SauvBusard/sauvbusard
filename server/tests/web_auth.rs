mod common;

use axum::http::{HeaderMap, Method, StatusCode, header};
use common::*;
use sauvbusard_server::auth::accounts;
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

fn register_body(pseudonym: &str, app: &TestApp, extra: Value) -> Value {
    let mut body = json!({
        "pseudonym": pseudonym,
        "password": PASSWORD,
        "first_name": "Prénom",
        "last_name": "Fictif",
        "email": format!("{pseudonym}@example.test"),
        "accepted_privacy_policy_version": app.state.config.privacy_policy_version,
        "accepted_terms_version": app.state.config.terms_version,
    });
    for (k, v) in extra.as_object().unwrap() {
        body[k] = v.clone();
    }
    body
}

fn max_age(h: &HeaderMap) -> i64 {
    h[header::SET_COOKIE]
        .to_str()
        .unwrap()
        .split("; ")
        .find_map(|p| p.strip_prefix("Max-Age="))
        .unwrap()
        .parse()
        .unwrap()
}

#[tokio::test]
async fn web_registration_sets_the_refresh_cookie_and_keeps_the_token_out_of_the_body() {
    let app = web_app().await;
    let (s, h, v) = app
        .send_h(
            Method::POST,
            "/api/v1/auth/register",
            &web_headers(),
            Some(register_body("web_zoe", &app, json!({"session": "web"}))),
        )
        .await;
    assert_eq!(s, StatusCode::CREATED, "{v}");
    assert_eq!(v["refresh_token"], Value::Null);
    assert!(v["access_token"].is_string());
    assert_eq!(v["user"]["status"], "pending");
    assert_eq!(v["recovery_codes"].as_array().unwrap().len(), 10);
    let raw = h[header::SET_COOKIE].to_str().unwrap();
    assert!(raw.starts_with("sb_refresh="));
    for attr in ["HttpOnly", "Secure", "SameSite=Strict", "Path=/api/v1/auth"] {
        assert!(raw.contains(attr), "{attr} in {raw}");
    }
    assert!((12 * 3600 - 2..=12 * 3600).contains(&max_age(&h)));

    let (s, h, v) = app
        .send_h(
            Method::POST,
            "/api/v1/auth/register",
            &web_headers(),
            Some(register_body(
                "web_remember",
                &app,
                json!({"session": "web", "remember": true}),
            )),
        )
        .await;
    assert_eq!(s, StatusCode::CREATED, "{v}");
    let thirty = 30 * 24 * 3600;
    assert!((thirty - 2..=thirty).contains(&max_age(&h)));
}

#[tokio::test]
async fn web_registration_needs_the_csrf_header_and_an_allowed_origin() {
    let app = web_app().await;
    for headers in [
        vec![("origin", ORIGIN)],
        vec![("x-requested-with", "sauvbusard")],
        vec![
            ("origin", "https://evil.example.test"),
            ("x-requested-with", "sauvbusard"),
        ],
    ] {
        let (s, h, v) = app
            .send_h(
                Method::POST,
                "/api/v1/auth/register",
                &headers,
                Some(register_body("web_eve", &app, json!({"session": "web"}))),
            )
            .await;
        assert_eq!(
            (s, v["code"].as_str()),
            (StatusCode::FORBIDDEN, Some("forbidden")),
            "{headers:?}"
        );
        assert!(!h.contains_key(header::SET_COOKIE));
    }
    assert_eq!(
        app.count("SELECT COUNT(*) FROM users WHERE pseudonym = 'web_eve'")
            .await,
        0
    );
}

#[tokio::test]
async fn app_registration_ignores_remember_and_keeps_the_token_in_the_body() {
    let app = web_app().await;
    let (s, h, v) = app
        .anon(
            Method::POST,
            "/auth/register",
            Some(register_body(
                "app_remember",
                &app,
                json!({"remember": true}),
            )),
        )
        .await;
    assert_eq!(s, StatusCode::CREATED);
    assert!(v["refresh_token"].is_string());
    assert!(!h.contains_key(header::SET_COOKIE));
    let (s, _, v) = app
        .anon(
            Method::POST,
            "/auth/register",
            Some(register_body(
                "bad_session",
                &app,
                json!({"session": "desktop"}),
            )),
        )
        .await;
    assert_eq!(
        (s, v["code"].as_str()),
        (StatusCode::UNPROCESSABLE_ENTITY, Some("validation"))
    );
}

#[tokio::test]
async fn a_rejected_account_gets_the_reason_in_the_detail() {
    let app = web_app().await;
    let (_, reg) = app.register("refuse_web").await;
    let id = reg["user"]["id"].as_str().unwrap().to_string();
    let token = reg["access_token"].as_str().unwrap().to_string();
    sqlx::query("UPDATE users SET status = 'rejected', status_reason = ? WHERE id = ?")
        .bind("inconnu du groupe")
        .bind(&id)
        .execute(&app.state.pool)
        .await
        .unwrap();
    let (s, _, v) = app.login("refuse_web", PASSWORD).await;
    assert_eq!(
        (
            s,
            v["user"]["status"].as_str(),
            v["user"]["status_reason"].as_str()
        ),
        (StatusCode::OK, Some("rejected"), Some("inconnu du groupe"))
    );
    let (s, _, v) = app.bearer(Method::GET, "/observations", &token, None).await;
    assert_eq!(
        (s, v["code"].as_str(), v["detail"].as_str()),
        (
            StatusCode::FORBIDDEN,
            Some("account_rejected"),
            Some("inconnu du groupe")
        )
    );

    sqlx::query("UPDATE users SET status_reason = NULL WHERE id = ?")
        .bind(&id)
        .execute(&app.state.pool)
        .await
        .unwrap();
    let (s, _, v) = app.bearer(Method::GET, "/observations", &token, None).await;
    assert_eq!(s, StatusCode::FORBIDDEN);
    assert_eq!(v["code"], "account_rejected");
    assert!(v["detail"].is_null());

    sqlx::query(
        "UPDATE users SET status = 'suspended', status_reason = 'motif interne' WHERE id = ?",
    )
    .bind(&id)
    .execute(&app.state.pool)
    .await
    .unwrap();
    let (s, _, v) = app.login("refuse_web", PASSWORD).await;
    assert_eq!(
        (s, v["code"].as_str()),
        (StatusCode::FORBIDDEN, Some("account_suspended"))
    );
    assert!(!v.to_string().contains("motif interne"));
}

async fn reset_code(app: &TestApp, user: &str) -> String {
    let mut tx = app.state.pool.begin().await.unwrap();
    let (code, _) = accounts::issue_reset_code(&app.state, &mut tx, user, (ADMIN, "admin_test"))
        .await
        .map_err(|e| e.code)
        .unwrap();
    tx.commit().await.unwrap();
    code
}

#[tokio::test]
async fn web_recovery_with_remember_sets_a_thirty_day_cookie() {
    let app = web_app().await;
    let code = reset_code(&app, ALICE).await;
    let (s, h, v) = app
        .send_h(
            Method::POST,
            "/api/v1/auth/recover",
            &web_headers(),
            Some(json!({"login": "alice_test", "code": code, "new_password": "brand-new-password-1", "session": "web", "remember": true})),
        )
        .await;
    assert_eq!(s, StatusCode::OK, "{v}");
    assert_eq!(v["refresh_token"], Value::Null);
    let thirty = 30 * 24 * 3600;
    assert!((thirty - 2..=thirty).contains(&max_age(&h)));

    let code = reset_code(&app, ALICE).await;
    let (s, h, _) = app
        .send_h(
            Method::POST,
            "/api/v1/auth/recover",
            &web_headers(),
            Some(json!({"login": "alice_test", "code": code, "new_password": "another-new-password-1", "session": "web"})),
        )
        .await;
    assert_eq!(s, StatusCode::OK);
    assert!((12 * 3600 - 2..=12 * 3600).contains(&max_age(&h)));
}

#[tokio::test]
async fn web_recovery_of_an_account_with_2fa_returns_the_challenge_and_remembers_the_choice() {
    let app = web_app().await;
    let code = reset_code(&app, ADMIN).await;
    let (s, h, v) = app
        .send_h(
            Method::POST,
            "/api/v1/auth/recover",
            &web_headers(),
            Some(json!({"login": "admin_test", "code": code, "new_password": "brand-new-password-1", "session": "web", "remember": true})),
        )
        .await;
    assert_eq!(s, StatusCode::OK, "{v}");
    assert_eq!(v["mfa_required"], true);
    assert!(v["mfa_token"].is_string());
    assert!(v["access_token"].is_null());
    assert!(!h.contains_key(header::SET_COOKIE));
    let (s, h, v) = app
        .send_h(
            Method::POST,
            "/api/v1/auth/login/mfa",
            &web_headers(),
            Some(json!({"mfa_token": v["mfa_token"], "code": app.totp(TOTP_SECRET, 0)})),
        )
        .await;
    assert_eq!(s, StatusCode::OK, "{v}");
    assert_eq!(v["user"]["mfa_session"], true);
    assert!((30 * 24 * 3600 - 2..=30 * 24 * 3600).contains(&max_age(&h)));
}
