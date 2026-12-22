mod common;

use axum::http::{Method, StatusCode, header};
use chrono::Duration;
use common::*;
use sauvbusard_server::auth::accounts;
use serde_json::{Value, json};

async fn recover(
    app: &TestApp,
    login: &str,
    code: &str,
) -> (StatusCode, axum::http::HeaderMap, Value) {
    app.anon(
        Method::POST,
        "/auth/recover",
        Some(json!({"login": login, "code": code, "new_password": "brand-new-password-1"})),
    )
    .await
}

async fn issue_reset(app: &TestApp, user: &str) -> String {
    let mut tx = app.state.pool.begin().await.unwrap();
    let (code, _) = accounts::issue_reset_code(&app.state, &mut tx, user, (ADMIN, "admin_test"))
        .await
        .map_err(|e| e.code)
        .unwrap();
    tx.commit().await.unwrap();
    code
}

#[tokio::test]
async fn recovery_code_resets_the_password_once_and_revokes_sessions() {
    let app = TestApp::seeded().await;
    let (_, reg) = app.register("oubli_test").await;
    let codes: Vec<String> = reg["recovery_codes"]
        .as_array()
        .unwrap()
        .iter()
        .map(|c| c.as_str().unwrap().to_string())
        .collect();
    let refresh = reg["refresh_token"].as_str().unwrap().to_string();

    let (s, _, v) = recover(&app, "OUBLI_TEST", &codes[0].to_uppercase()).await;
    assert_eq!(s, StatusCode::OK);
    assert_eq!(v["user"]["recovery_codes_remaining"], 9);
    assert!(v["access_token"].is_string());
    let (s, _, _) = app.login("oubli_test", PASSWORD).await;
    assert_eq!(s, StatusCode::UNAUTHORIZED);
    let (s, _, _) = app.login("oubli_test", "brand-new-password-1").await;
    assert_eq!(s, StatusCode::OK);
    let (s, _, _) = app
        .anon(
            Method::POST,
            "/auth/refresh",
            Some(json!({"refresh_token": refresh})),
        )
        .await;
    assert_eq!(s, StatusCode::UNAUTHORIZED);

    let (s, _, v) = recover(&app, "oubli_test", &codes[0]).await;
    assert_eq!(
        (s, v["code"].as_str()),
        (StatusCode::UNAUTHORIZED, Some("recovery_invalid"))
    );

    let token = v_token(&app, "oubli_test", "brand-new-password-1").await;
    let (_, _, events) = app
        .bearer(Method::GET, "/me/security-events", &token, None)
        .await;
    let kinds: Vec<&str> = events
        .as_array()
        .unwrap()
        .iter()
        .map(|e| e["kind"].as_str().unwrap())
        .collect();
    assert!(kinds.contains(&"password_recovered"));
    assert!(kinds.contains(&"registered"));
    assert!(
        events
            .as_array()
            .unwrap()
            .iter()
            .all(|e| e["by_admin"] == false)
    );

    let (s, _, v) = app
        .anon(
            Method::POST,
            "/auth/recover",
            Some(json!({"login": "oubli_test", "code": codes[1], "new_password": "short"})),
        )
        .await;
    assert_eq!(
        (s, v["code"].as_str()),
        (StatusCode::UNPROCESSABLE_ENTITY, Some("validation"))
    );
}

async fn v_token(app: &TestApp, login: &str, password: &str) -> String {
    let (_, _, v) = app.login(login, password).await;
    v["access_token"].as_str().unwrap().to_string()
}

#[tokio::test]
async fn unknown_pseudonym_and_wrong_code_answer_identically() {
    let app = TestApp::seeded().await;
    let (s1, h1, v1) = recover(&app, "alice_test", "aaaa-bbbb-cccc").await;
    let (s2, h2, v2) = recover(&app, "personne_inconnue", "aaaa-bbbb-cccc").await;
    assert_eq!((s1, &v1), (s2, &v2));
    assert_eq!(s1, StatusCode::UNAUTHORIZED);
    assert_eq!(v1["code"], "recovery_invalid");
    assert_eq!(h1[header::CONTENT_TYPE], h2[header::CONTENT_TYPE]);
    let (s, _, v) = recover(&app, "alice_test", "n").await;
    assert_eq!(
        (s, v["code"].as_str()),
        (StatusCode::UNAUTHORIZED, Some("recovery_invalid"))
    );
}

#[tokio::test]
async fn five_failures_lock_recovery_for_an_hour_and_success_resets_the_counter() {
    let app = TestApp::seeded().await;
    let (_, reg) = app.register("verrou_test").await;
    let good: Vec<String> = reg["recovery_codes"]
        .as_array()
        .unwrap()
        .iter()
        .map(|c| c.as_str().unwrap().to_string())
        .collect();
    for _ in 0..2 {
        let (s, _, _) = recover(&app, "verrou_test", "aaaa-bbbb-cccc").await;
        assert_eq!(s, StatusCode::UNAUTHORIZED);
    }
    let (s, _, _) = recover(&app, "verrou_test", &good[0]).await;
    assert_eq!(s, StatusCode::OK);
    for _ in 0..4 {
        let (s, _, _) = recover(&app, "verrou_test", "aaaa-bbbb-cccc").await;
        assert_eq!(s, StatusCode::UNAUTHORIZED);
    }
    let (s, _, v) = recover(&app, "verrou_test", "aaaa-bbbb-cccc").await;
    assert_eq!(
        (s, v["code"].as_str()),
        (StatusCode::UNAUTHORIZED, Some("recovery_invalid"))
    );
    let (s, h, v) = recover(&app, "verrou_test", &good[1]).await;
    assert_eq!(
        (s, v["code"].as_str()),
        (StatusCode::TOO_MANY_REQUESTS, Some("recovery_locked"))
    );
    assert!(h.contains_key(header::RETRY_AFTER));
    app.state.clock.advance(Duration::minutes(61));
    let (s, _, _) = recover(&app, "verrou_test", &good[1]).await;
    assert_eq!(s, StatusCode::OK);
}

#[tokio::test]
async fn recovery_is_limited_per_ip() {
    let app = TestApp::seeded().await;
    for _ in 0..10 {
        let (s, _, _) = recover(&app, "personne_inconnue", "aaaa-bbbb-cccc").await;
        assert_eq!(s, StatusCode::UNAUTHORIZED);
    }
    let (s, h, v) = recover(&app, "personne_inconnue", "aaaa-bbbb-cccc").await;
    assert_eq!(
        (s, v["code"].as_str()),
        (StatusCode::TOO_MANY_REQUESTS, Some("rate_limited"))
    );
    assert!(h.contains_key(header::RETRY_AFTER));
}

#[tokio::test]
async fn admin_reset_code_is_single_use_expires_and_is_replaced() {
    let app = TestApp::seeded().await;
    let first = issue_reset(&app, ALICE).await;
    let parts: Vec<&str> = first.split('-').collect();
    assert_eq!((parts.len(), parts[0].len(), parts[1].len()), (2, 5, 5));
    let hash: String = sqlx::query_scalar("SELECT code_hash FROM reset_codes WHERE user_id = ?")
        .bind(ALICE)
        .fetch_one(&app.state.pool)
        .await
        .unwrap();
    assert!(!hash.contains(&first.replace('-', "").to_lowercase()));

    let second = issue_reset(&app, ALICE).await;
    let rows: i64 = sqlx::query_scalar("SELECT COUNT(*) FROM reset_codes WHERE user_id = ?")
        .bind(ALICE)
        .fetch_one(&app.state.pool)
        .await
        .unwrap();
    assert_eq!(rows, 1);
    let (s, _, v) = recover(&app, "alice_test", &first).await;
    assert_eq!(
        (s, v["code"].as_str()),
        (StatusCode::UNAUTHORIZED, Some("recovery_invalid"))
    );

    app.state.clock.advance(Duration::minutes(29));
    let (s, _, _) = recover(&app, "alice_test", &second.to_lowercase()).await;
    assert_eq!(s, StatusCode::OK);
    let (s, _, _) = recover(&app, "alice_test", &second).await;
    assert_eq!(s, StatusCode::UNAUTHORIZED);

    let (_, _, v) = app.login("alice_test", "brand-new-password-1").await;
    let token = v["access_token"].as_str().unwrap();
    let (_, _, events) = app
        .bearer(Method::GET, "/me/security-events", token, None)
        .await;
    let by_admin: Vec<(&str, bool)> = events
        .as_array()
        .unwrap()
        .iter()
        .map(|e| {
            (
                e["kind"].as_str().unwrap(),
                e["by_admin"].as_bool().unwrap(),
            )
        })
        .collect();
    assert!(by_admin.contains(&("password_reset_by_admin", true)));
    assert!(by_admin.contains(&("reset_code_issued", true)));
    let logged: Vec<String> = sqlx::query_scalar("SELECT action FROM admin_events")
        .fetch_all(&app.state.pool)
        .await
        .unwrap();
    assert_eq!(logged, ["reset_code_issued", "reset_code_issued"]);
    let detail: Vec<String> = sqlx::query_scalar("SELECT detail FROM admin_events")
        .fetch_all(&app.state.pool)
        .await
        .unwrap();
    assert!(
        detail
            .iter()
            .all(|d| !d.contains(&second) && !d.contains(&first))
    );
}

#[tokio::test]
async fn reset_code_expires_after_thirty_minutes() {
    let app = TestApp::seeded().await;
    let code = issue_reset(&app, BOB).await;
    app.state.clock.advance(Duration::minutes(31));
    let (s, _, v) = recover(&app, "bob_test", &code).await;
    assert_eq!(
        (s, v["code"].as_str()),
        (StatusCode::UNAUTHORIZED, Some("recovery_invalid"))
    );
}

#[tokio::test]
async fn recovery_keeps_2fa_and_returns_a_challenge() {
    let app = TestApp::seeded().await;
    let code = issue_reset(&app, ADMIN).await;
    let (s, _, v) = recover(&app, "admin_test", &code).await;
    assert_eq!(s, StatusCode::OK);
    assert_eq!(v["mfa_required"], true);
    assert!(v.get("access_token").is_none());
    let totp = app.totp(TOTP_SECRET, 0);
    let (s, _, v) = app
        .anon(
            Method::POST,
            "/auth/login/mfa",
            Some(json!({"mfa_token": v["mfa_token"], "code": totp})),
        )
        .await;
    assert_eq!(s, StatusCode::OK);
    assert_eq!(v["user"]["mfa_session"], true);
    let enabled: Option<String> =
        sqlx::query_scalar("SELECT totp_enabled_at FROM users WHERE id = ?")
            .bind(ADMIN)
            .fetch_one(&app.state.pool)
            .await
            .unwrap();
    assert!(enabled.is_some());
}

#[tokio::test]
async fn suspended_account_cannot_recover_and_the_code_survives() {
    let app = TestApp::seeded().await;
    let code = issue_reset(&app, BOB).await;
    app.set_status(BOB, "suspended").await;
    let (s, _, v) = recover(&app, "bob_test", &code).await;
    assert_eq!(
        (s, v["code"].as_str()),
        (StatusCode::FORBIDDEN, Some("account_suspended"))
    );
    let left: i64 = sqlx::query_scalar("SELECT COUNT(*) FROM reset_codes WHERE user_id = ?")
        .bind(BOB)
        .fetch_one(&app.state.pool)
        .await
        .unwrap();
    assert_eq!(left, 1);
}

#[tokio::test]
async fn regenerating_codes_replaces_the_old_ones() {
    let app = TestApp::seeded().await;
    let (_, reg) = app.register("regen_test").await;
    let token = reg["access_token"].as_str().unwrap().to_string();
    let old = reg["recovery_codes"][0].as_str().unwrap().to_string();
    let (s, _, v) = app
        .bearer(
            Method::POST,
            "/me/recovery-codes",
            &token,
            Some(json!({"password": "wrong-password-1"})),
        )
        .await;
    assert_eq!(
        (s, v["code"].as_str()),
        (StatusCode::UNAUTHORIZED, Some("invalid_credentials"))
    );
    let (s, _, v) = app
        .bearer(
            Method::POST,
            "/me/recovery-codes",
            &token,
            Some(json!({"password": PASSWORD})),
        )
        .await;
    assert_eq!(s, StatusCode::OK);
    assert_eq!(v["recovery_codes"].as_array().unwrap().len(), 10);
    let (s, _, _) = recover(&app, "regen_test", &old).await;
    assert_eq!(s, StatusCode::UNAUTHORIZED);
    let fresh = v["recovery_codes"][0].as_str().unwrap();
    let (s, _, _) = recover(&app, "regen_test", fresh).await;
    assert_eq!(s, StatusCode::OK);
    let kinds: Vec<String> = sqlx::query_scalar(
        "SELECT kind FROM account_events WHERE kind = 'recovery_codes_regenerated'",
    )
    .fetch_all(&app.state.pool)
    .await
    .unwrap();
    assert_eq!(kinds.len(), 1);
}
