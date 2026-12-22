mod common;

use axum::http::{Method, StatusCode};
use chrono::Duration;
use common::*;
use sauvbusard_server::auth::accounts;
use sauvbusard_server::auth::crypto::{base32_decode, base32_encode, hotp};
use serde_json::{Value, json};

#[test]
fn totp_matches_rfc_6238_appendix_b_vectors() {
    let secret = b"12345678901234567890";
    for (time, expected) in [
        (59u64, "94287082"),
        (1111111109, "07081804"),
        (1111111111, "14050471"),
        (1234567890, "89005924"),
        (2000000000, "69279037"),
        (20000000000, "65353130"),
    ] {
        assert_eq!(hotp(secret, time / 30, 8), expected, "t={time}");
    }
}

#[test]
fn base32_round_trips_and_accepts_both_cases() {
    let raw = b"12345678901234567890";
    let enc = base32_encode(raw);
    assert_eq!(enc.to_uppercase(), "GEZDGNBVGY3TQOJQGEZDGNBVGY3TQOJQ");
    assert_eq!(base32_decode(&enc).unwrap(), raw);
    assert_eq!(
        base32_decode("GEZDGNBVGY3TQOJQGEZDGNBVGY3TQOJQ").unwrap(),
        raw
    );
    assert!(base32_decode("1!").is_none());
}

async fn active_user(app: &TestApp, pseudonym: &str) -> (String, String) {
    let (_, reg) = app.register_active(pseudonym).await;
    (
        reg["user"]["id"].as_str().unwrap().to_string(),
        reg["access_token"].as_str().unwrap().to_string(),
    )
}

async fn enrol(app: &TestApp, token: &str) -> (Vec<u8>, Vec<String>) {
    let (s, _, v) = app
        .bearer(
            Method::POST,
            "/me/2fa/setup",
            token,
            Some(json!({"password": PASSWORD})),
        )
        .await;
    assert_eq!(s, StatusCode::OK);
    let b32 = v["secret"].as_str().unwrap();
    assert_eq!(b32.len(), 32);
    let uri = v["otpauth_uri"].as_str().unwrap();
    assert!(uri.starts_with("otpauth://totp/SauvBusard:"));
    assert!(uri.contains(&format!("secret={b32}")));
    assert!(uri.ends_with("issuer=SauvBusard&algorithm=SHA1&digits=6&period=30"));
    let secret = base32_decode(b32).unwrap();
    let (s, _, v) = app
        .bearer(
            Method::POST,
            "/me/2fa/enable",
            token,
            Some(json!({"code": app.totp(&secret, 0)})),
        )
        .await;
    assert_eq!(s, StatusCode::OK);
    let codes = v["recovery_codes"]
        .as_array()
        .unwrap()
        .iter()
        .map(|c| c.as_str().unwrap().to_string())
        .collect();
    (secret, codes)
}

async fn challenge(app: &TestApp, login: &str) -> String {
    let (s, _, v) = app.login(login, PASSWORD).await;
    assert_eq!(s, StatusCode::OK);
    assert_eq!(v["mfa_required"], true);
    assert_eq!(v["expires_in"], 300);
    v["mfa_token"].as_str().unwrap().to_string()
}

async fn mfa_login(
    app: &TestApp,
    token: &str,
    code: &str,
) -> (StatusCode, axum::http::HeaderMap, Value) {
    app.anon(
        Method::POST,
        "/auth/login/mfa",
        Some(json!({"mfa_token": token, "code": code})),
    )
    .await
}

#[tokio::test]
async fn enrolment_login_replay_and_window() {
    let app = TestApp::seeded().await;
    let (id, token) = active_user(&app, "deuxfa_test").await;
    let (s, _, v) = app
        .bearer(
            Method::POST,
            "/me/2fa/setup",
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
            "/me/2fa/enable",
            &token,
            Some(json!({"code": "000000"})),
        )
        .await;
    assert_eq!(
        (s, v["code"].as_str()),
        (StatusCode::UNPROCESSABLE_ENTITY, Some("validation"))
    );

    let (_, _, first) = app
        .bearer(
            Method::POST,
            "/me/2fa/setup",
            &token,
            Some(json!({"password": PASSWORD})),
        )
        .await;
    let (_, _, second) = app
        .bearer(
            Method::POST,
            "/me/2fa/setup",
            &token,
            Some(json!({"password": PASSWORD})),
        )
        .await;
    assert_ne!(first["secret"], second["secret"]);
    let stale = base32_decode(first["secret"].as_str().unwrap()).unwrap();
    let (s, _, v) = app
        .bearer(
            Method::POST,
            "/me/2fa/enable",
            &token,
            Some(json!({"code": app.totp(&stale, 0)})),
        )
        .await;
    assert_eq!(
        (s, v["code"].as_str()),
        (StatusCode::UNAUTHORIZED, Some("mfa_invalid"))
    );
    let secret = base32_decode(second["secret"].as_str().unwrap()).unwrap();
    let code = app.totp(&secret, 0);
    let (s, _, v) = app
        .bearer(
            Method::POST,
            "/me/2fa/enable",
            &token,
            Some(json!({"code": code})),
        )
        .await;
    assert_eq!(s, StatusCode::OK);
    assert_eq!(v["recovery_codes"].as_array().unwrap().len(), 10);

    let stored: String = sqlx::query_scalar("SELECT totp_secret FROM users WHERE id = ?")
        .bind(&id)
        .fetch_one(&app.state.pool)
        .await
        .unwrap();
    assert!(stored.starts_with("v1:"));
    assert!(
        !stored
            .to_lowercase()
            .contains(&base32_encode(&secret)[..12])
    );
    let pending: Option<String> =
        sqlx::query_scalar("SELECT totp_pending_secret FROM users WHERE id = ?")
            .bind(&id)
            .fetch_one(&app.state.pool)
            .await
            .unwrap();
    assert!(pending.is_none());

    let (_, _, me) = app.bearer(Method::GET, "/me", &token, None).await;
    assert_eq!(me["totp_enabled"], true);
    assert_eq!(me["mfa_session"], true);
    let (s, _, v) = app
        .bearer(
            Method::POST,
            "/me/2fa/setup",
            &token,
            Some(json!({"password": PASSWORD})),
        )
        .await;
    assert_eq!(
        (s, v["code"].as_str()),
        (StatusCode::UNPROCESSABLE_ENTITY, Some("validation"))
    );

    let ch = challenge(&app, "deuxfa_test").await;
    let (s, _, v) = mfa_login(&app, &ch, &code).await;
    assert_eq!(
        (s, v["code"].as_str()),
        (StatusCode::UNAUTHORIZED, Some("mfa_invalid"))
    );
    app.state.clock.advance(Duration::seconds(30));
    let ch = challenge(&app, "deuxfa_test").await;
    let (s, _, v) = mfa_login(&app, &ch, &app.totp(&secret, -1)).await;
    assert_eq!(
        (s, v["code"].as_str()),
        (StatusCode::UNAUTHORIZED, Some("mfa_invalid"))
    );
    let (s, _, v) = mfa_login(&app, &ch, &app.totp(&secret, 1)).await;
    assert_eq!(s, StatusCode::OK);
    assert_eq!(v["user"]["mfa_session"], true);
    let (s, _, _) = mfa_login(&app, &ch, &app.totp(&secret, 1)).await;
    assert_eq!(s, StatusCode::UNAUTHORIZED);

    app.state.clock.advance(Duration::seconds(90));
    let ch = challenge(&app, "deuxfa_test").await;
    let (s, _, _) = mfa_login(&app, &ch, &app.totp(&secret, -2)).await;
    assert_eq!(s, StatusCode::UNAUTHORIZED);
    let (s, _, _) = mfa_login(&app, &ch, &app.totp(&secret, 0)).await;
    assert_eq!(s, StatusCode::OK);
}

#[tokio::test]
async fn enabling_revokes_other_sessions_and_marks_the_current_one() {
    let app = TestApp::seeded().await;
    let (_, reg) = app.register_active("sessions_test").await;
    let token = reg["access_token"].as_str().unwrap().to_string();
    let other = reg["refresh_token"].as_str().unwrap().to_string();
    let (_, _, again) = app.login("sessions_test", PASSWORD).await;
    let current = again["access_token"].as_str().unwrap().to_string();
    let current_refresh = again["refresh_token"].as_str().unwrap().to_string();
    let (_, codes) = enrol(&app, &current).await;
    assert_eq!(codes.len(), 10);
    let (s, _, _) = app
        .anon(
            Method::POST,
            "/auth/refresh",
            Some(json!({"refresh_token": other})),
        )
        .await;
    assert_eq!(s, StatusCode::UNAUTHORIZED);
    let (s, _, v) = app
        .anon(
            Method::POST,
            "/auth/refresh",
            Some(json!({"refresh_token": current_refresh})),
        )
        .await;
    assert_eq!(s, StatusCode::OK);
    assert_eq!(v["user"]["mfa_session"], true);
    let (s, _, _) = app.bearer(Method::GET, "/me", &token, None).await;
    assert_eq!(s, StatusCode::UNAUTHORIZED);
    let (_, _, me) = app.bearer(Method::GET, "/me", &current, None).await;
    assert_eq!(me["mfa_session"], true);
}

#[tokio::test]
async fn recovery_code_replaces_the_totp_code_once() {
    let app = TestApp::seeded().await;
    let (_, token) = active_user(&app, "secours_test").await;
    let (secret, codes) = enrol(&app, &token).await;
    let ch = challenge(&app, "secours_test").await;
    let (s, _, v) = mfa_login(&app, &ch, &codes[0]).await;
    assert_eq!(s, StatusCode::OK);
    assert_eq!(v["user"]["recovery_codes_remaining"], 9);
    let ch = challenge(&app, "secours_test").await;
    let (s, _, _) = mfa_login(&app, &ch, &codes[0]).await;
    assert_eq!(s, StatusCode::UNAUTHORIZED);
    app.state.clock.advance(Duration::seconds(60));
    let (s, _, _) = mfa_login(&app, &ch, &app.totp(&secret, 0)).await;
    assert_eq!(s, StatusCode::OK);
}

#[tokio::test]
async fn challenge_token_expires_and_allows_five_attempts() {
    let app = TestApp::seeded().await;
    let (_, token) = active_user(&app, "essais_test").await;
    let (secret, _) = enrol(&app, &token).await;
    app.state.clock.advance(Duration::seconds(30));

    let (s, _, v) = mfa_login(&app, "inconnu", "123456").await;
    assert_eq!(
        (s, v["code"].as_str()),
        (StatusCode::UNAUTHORIZED, Some("mfa_invalid"))
    );

    let ch = challenge(&app, "essais_test").await;
    for _ in 0..5 {
        let (s, _, _) = mfa_login(&app, &ch, "000000").await;
        assert_eq!(s, StatusCode::UNAUTHORIZED);
    }
    let (s, _, _) = mfa_login(&app, &ch, &app.totp(&secret, 0)).await;
    assert_eq!(s, StatusCode::UNAUTHORIZED);

    let ch = challenge(&app, "essais_test").await;
    app.state.clock.advance(Duration::seconds(301));
    let (s, _, v) = mfa_login(&app, &ch, &app.totp(&secret, 0)).await;
    assert_eq!(
        (s, v["code"].as_str()),
        (StatusCode::UNAUTHORIZED, Some("mfa_invalid"))
    );
}

#[tokio::test]
async fn ten_wrong_codes_in_an_hour_lock_2fa_for_fifteen_minutes() {
    let app = TestApp::seeded().await;
    let (_, token) = active_user(&app, "bloque_test").await;
    let (secret, _) = enrol(&app, &token).await;
    app.state.clock.advance(Duration::seconds(30));
    for _ in 0..2 {
        let ch = challenge(&app, "bloque_test").await;
        for _ in 0..5 {
            let (s, _, v) = mfa_login(&app, &ch, "000000").await;
            assert_eq!(
                (s, v["code"].as_str()),
                (StatusCode::UNAUTHORIZED, Some("mfa_invalid"))
            );
        }
    }
    let (s, h, v) = app.login("bloque_test", PASSWORD).await;
    assert_eq!(
        (s, v["code"].as_str()),
        (StatusCode::TOO_MANY_REQUESTS, Some("mfa_locked"))
    );
    assert!(h.contains_key("retry-after"));
    let (s, _, v) = app
        .bearer(
            Method::POST,
            "/me/2fa/disable",
            &token,
            Some(json!({"password": PASSWORD, "code": app.totp(&secret, 0)})),
        )
        .await;
    assert_eq!(
        (s, v["code"].as_str()),
        (StatusCode::TOO_MANY_REQUESTS, Some("mfa_locked"))
    );
    app.state.clock.advance(Duration::minutes(16));
    let ch = challenge(&app, "bloque_test").await;
    let (s, _, _) = mfa_login(&app, &ch, &app.totp(&secret, 0)).await;
    assert_eq!(s, StatusCode::OK);
}

#[tokio::test]
async fn repeated_lockouts_lock_for_longer_until_a_good_code_resets_them() {
    use sauvbusard_server::auth::accounts::mfa_lock_minutes;
    assert_eq!(
        [0, 1, 2, 3, 9].map(mfa_lock_minutes),
        [15, 60, 240, 960, 1440]
    );
    let app = TestApp::seeded().await;
    let (_, token) = active_user(&app, "escalade_test").await;
    let (secret, _) = enrol(&app, &token).await;
    app.state.clock.advance(Duration::seconds(30));
    let burn = || async {
        for _ in 0..2 {
            let ch = challenge(&app, "escalade_test").await;
            for _ in 0..5 {
                let (s, _, _) = mfa_login(&app, &ch, "000000").await;
                assert_eq!(s, StatusCode::UNAUTHORIZED);
            }
        }
    };
    burn().await;
    app.state.clock.advance(Duration::minutes(16));
    burn().await;
    app.state.clock.advance(Duration::minutes(16));
    let (s, _, v) = app.login("escalade_test", PASSWORD).await;
    assert_eq!(
        (s, v["code"].as_str()),
        (StatusCode::TOO_MANY_REQUESTS, Some("mfa_locked")),
        "the second lockout lasts an hour"
    );
    app.state.clock.advance(Duration::minutes(46));
    let ch = challenge(&app, "escalade_test").await;
    let (s, _, _) = mfa_login(&app, &ch, &app.totp(&secret, 0)).await;
    assert_eq!(s, StatusCode::OK);
    let lockouts: i64 =
        sqlx::query_scalar("SELECT mfa_lockouts FROM users WHERE pseudonym = 'escalade_test'")
            .fetch_one(&app.state.pool)
            .await
            .unwrap();
    assert_eq!(lockouts, 0);
}

#[tokio::test]
async fn failure_window_is_one_hour() {
    let app = TestApp::seeded().await;
    let (_, token) = active_user(&app, "fenetre_test").await;
    let (secret, _) = enrol(&app, &token).await;
    app.state.clock.advance(Duration::seconds(30));
    let ch = challenge(&app, "fenetre_test").await;
    for _ in 0..5 {
        mfa_login(&app, &ch, "000000").await;
    }
    let ch2 = challenge(&app, "fenetre_test").await;
    for _ in 0..4 {
        mfa_login(&app, &ch2, "000000").await;
    }
    app.state.clock.advance(Duration::minutes(61));
    let ch = challenge(&app, "fenetre_test").await;
    let (s, _, _) = mfa_login(&app, &ch, "000000").await;
    assert_eq!(s, StatusCode::UNAUTHORIZED);
    let (s, _, _) = mfa_login(&app, &ch, &app.totp(&secret, 0)).await;
    assert_eq!(s, StatusCode::OK);
}

#[tokio::test]
async fn disable_needs_password_and_code_and_revokes_other_sessions() {
    let app = TestApp::seeded().await;
    let (_, token) = active_user(&app, "retrait_test").await;
    let (secret, codes) = enrol(&app, &token).await;
    let (_, _, again) = app.login("retrait_test", PASSWORD).await;
    let ch = again["mfa_token"].as_str().unwrap().to_string();
    app.state.clock.advance(Duration::seconds(30));
    let (_, _, other) = mfa_login(&app, &ch, &app.totp(&secret, 0)).await;
    let other_refresh = other["refresh_token"].as_str().unwrap().to_string();

    let (s, _, v) = app
        .bearer(
            Method::POST,
            "/me/2fa/disable",
            &token,
            Some(json!({"password": PASSWORD})),
        )
        .await;
    assert_eq!(
        (s, v["code"].as_str()),
        (StatusCode::UNAUTHORIZED, Some("mfa_invalid"))
    );
    let (s, _, v) = app
        .bearer(
            Method::POST,
            "/me/2fa/disable",
            &token,
            Some(json!({"password": "wrong-password-1", "code": codes[0]})),
        )
        .await;
    assert_eq!(
        (s, v["code"].as_str()),
        (StatusCode::UNAUTHORIZED, Some("invalid_credentials"))
    );
    let (s, _, _) = app
        .bearer(
            Method::POST,
            "/me/2fa/disable",
            &token,
            Some(json!({"password": PASSWORD, "code": codes[0]})),
        )
        .await;
    assert_eq!(s, StatusCode::NO_CONTENT);
    let (_, _, me) = app.bearer(Method::GET, "/me", &token, None).await;
    assert_eq!(
        (me["totp_enabled"].clone(), me["mfa_session"].clone()),
        (json!(false), json!(false))
    );
    let (s, _, _) = app
        .anon(
            Method::POST,
            "/auth/refresh",
            Some(json!({"refresh_token": other_refresh})),
        )
        .await;
    assert_eq!(s, StatusCode::UNAUTHORIZED);
    let (s, _, v) = app.login("retrait_test", PASSWORD).await;
    assert_eq!(s, StatusCode::OK);
    assert!(v["access_token"].is_string());
    let (_, _, events) = app
        .bearer(Method::GET, "/me/security-events", &token, None)
        .await;
    let kinds: Vec<&str> = events
        .as_array()
        .unwrap()
        .iter()
        .map(|e| e["kind"].as_str().unwrap())
        .collect();
    assert_eq!(&kinds[..2], ["mfa_disabled", "mfa_enabled"]);
}

#[tokio::test]
async fn refresh_does_not_ask_for_2fa_again_and_keeps_the_admin_claim() {
    let app = TestApp::seeded().await;
    let ch = challenge(&app, "admin_test").await;
    let (s, _, v) = mfa_login(&app, &ch, &app.totp(TOTP_SECRET, 0)).await;
    assert_eq!(s, StatusCode::OK);
    let access = v["access_token"].as_str().unwrap().to_string();
    let (s, _, _) = app.bearer(Method::GET, "/admin/audit", &access, None).await;
    assert_eq!(s, StatusCode::OK);
    let mut refresh = v["refresh_token"].as_str().unwrap().to_string();
    for _ in 0..2 {
        let (s, _, v) = app
            .anon(
                Method::POST,
                "/auth/refresh",
                Some(json!({"refresh_token": refresh})),
            )
            .await;
        assert_eq!(s, StatusCode::OK);
        assert!(v.get("mfa_required").is_none());
        assert_eq!(v["user"]["mfa_session"], true);
        let access = v["access_token"].as_str().unwrap();
        let (s, _, _) = app.bearer(Method::GET, "/admin/audit", access, None).await;
        assert_eq!(s, StatusCode::OK);
        refresh = v["refresh_token"].as_str().unwrap().to_string();
    }
}

#[tokio::test]
async fn admin_reset_removes_2fa_revokes_sessions_and_is_visible_to_the_user() {
    let app = TestApp::seeded().await;
    let (id, token) = active_user(&app, "perdu_test").await;
    let (_, _, again) = app.login("perdu_test", PASSWORD).await;
    let refresh = again["refresh_token"].as_str().unwrap().to_string();
    enrol(&app, &token).await;
    let mut tx = app.state.pool.begin().await.unwrap();
    accounts::reset_totp(&app.state, &mut tx, &id, (ADMIN, "admin_test"))
        .await
        .unwrap();
    tx.commit().await.unwrap();

    let (s, _, _) = app
        .anon(
            Method::POST,
            "/auth/refresh",
            Some(json!({"refresh_token": refresh})),
        )
        .await;
    assert_eq!(s, StatusCode::UNAUTHORIZED);
    let (s, _, v) = app.login("perdu_test", PASSWORD).await;
    assert_eq!(s, StatusCode::OK);
    assert!(v.get("mfa_required").is_none());
    assert_eq!(v["user"]["totp_enabled"], false);
    let access = v["access_token"].as_str().unwrap();
    let (_, _, events) = app
        .bearer(Method::GET, "/me/security-events", access, None)
        .await;
    assert_eq!(events[0]["kind"], "mfa_reset_by_admin");
    assert_eq!(events[0]["by_admin"], true);
    let logged: Vec<String> = sqlx::query_scalar("SELECT action FROM admin_events")
        .fetch_all(&app.state.pool)
        .await
        .unwrap();
    assert_eq!(logged, ["mfa_reset"]);
}

#[tokio::test]
async fn regenerating_codes_with_2fa_requires_a_code() {
    let app = TestApp::seeded().await;
    let (_, token) = active_user(&app, "regen2_test").await;
    let (secret, codes) = enrol(&app, &token).await;
    let (s, _, v) = app
        .bearer(
            Method::POST,
            "/me/recovery-codes",
            &token,
            Some(json!({"password": PASSWORD})),
        )
        .await;
    assert_eq!(
        (s, v["code"].as_str()),
        (StatusCode::UNAUTHORIZED, Some("mfa_invalid"))
    );
    app.state.clock.advance(Duration::seconds(60));
    let (s, _, v) = app
        .bearer(
            Method::POST,
            "/me/recovery-codes",
            &token,
            Some(json!({"password": PASSWORD, "code": app.totp(&secret, 0)})),
        )
        .await;
    assert_eq!(s, StatusCode::OK);
    assert_ne!(v["recovery_codes"][0], codes[0]);
    let (_, _, me) = app.bearer(Method::GET, "/me", &token, None).await;
    assert_eq!(me["recovery_codes_remaining"], 10);
}

#[tokio::test]
async fn missing_account_key_is_refused_at_startup() {
    let dir = tempfile::tempdir().unwrap();
    let cli = config_args(dir.path(), &[]);
    assert!(cli.config.validate_for_serve().is_ok());
    let mut missing = cli.config.clone();
    missing.account_secrets_key = None;
    assert!(missing.validate_for_serve().is_err());
    let bad = config_args(dir.path(), &["--account-secrets-key", "dG9vLXNob3J0"]);
    assert!(bad.config.validate_for_serve().is_err());
    let grace = config_args(dir.path(), &["--account-deletion-grace-days", "29"]);
    assert!(grace.config.validate_for_serve().is_err());
}
