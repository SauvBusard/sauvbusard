mod common;

use axum::http::{Method, StatusCode, header};
use chrono::Duration;
use common::*;
use serde_json::json;

#[tokio::test]
async fn register_records_consent_and_logs_in() {
    let app = TestApp::new().await;
    let (status, body) = app.register("new_user").await;
    assert_eq!(status, StatusCode::CREATED);
    assert_eq!(body["token_type"], "Bearer");
    assert_eq!(body["user"]["role"], "observer");
    assert_eq!(body["user"]["consent_required"], false);
    assert_eq!(
        body["user"]["accepted_privacy_policy_version"],
        "2026-12-25"
    );
    let token = body["access_token"].as_str().unwrap().to_string();

    let (s, _, consents) = app
        .send(Method::GET, "/api/v1/me/consents", Some(&token), None)
        .await;
    assert_eq!(s, StatusCode::OK);
    assert_eq!(consents.as_array().unwrap().len(), 1);
    assert_eq!(consents[0]["privacy_policy_version"], "2026-12-25");

    let (s, _, me) = app
        .send(Method::GET, "/api/v1/me", Some(&token), None)
        .await;
    assert_eq!(s, StatusCode::OK);
    assert_eq!(me["email"], "new_user@example.test");
    assert_eq!(me["status"], "pending");
}

#[tokio::test]
async fn register_rejects_bad_input_and_duplicates() {
    let app = TestApp::new().await;
    let (s, _) = app.register("user_a").await;
    assert_eq!(s, StatusCode::CREATED);
    let (s, v) = app.register("USER_A").await;
    assert_eq!(
        (s, v["code"].as_str()),
        (StatusCode::CONFLICT, Some("pseudonym_taken"))
    );

    let (s, _, v) = app
        .anon(
            Method::POST,
            "/auth/register",
            Some(json!({"pseudonym": "user_c", "password": "short", "accepted_privacy_policy_version": "2026-12-25", "accepted_terms_version": "2026-12-21"})),
        )
        .await;
    assert_eq!(s, StatusCode::UNPROCESSABLE_ENTITY);
    assert_eq!(v["code"], "validation");
    assert_eq!(v["errors"][0]["field"], "password");

    let (s, _, v) = app
        .anon(
            Method::POST,
            "/auth/register",
            Some(json!({"pseudonym": "user_c", "password": PASSWORD, "first_name": "Prénom", "last_name": "Fictif", "email": "user_c@example.test", "accepted_privacy_policy_version": "1999-01-01", "accepted_terms_version": "2026-12-21"})),
        )
        .await;
    assert_eq!(s, StatusCode::UNPROCESSABLE_ENTITY);
    assert_eq!(v["code"], "consent_version_mismatch");
}

#[tokio::test]
async fn policy_change_requires_new_consent() {
    let app = TestApp::new().await;
    let (_, body) = app.register("user_a").await;
    let _ = body;
    let next = app.reconfigured(&["--privacy-policy-version", "2027-01-01"]);
    let (s, _, login) = next
        .anon(
            Method::POST,
            "/auth/login",
            Some(json!({"login": "user_a", "password": PASSWORD})),
        )
        .await;
    assert_eq!(s, StatusCode::OK);
    assert_eq!(login["user"]["consent_required"], true);
    assert_eq!(
        login["user"]["accepted_privacy_policy_version"],
        "2026-12-25"
    );
    let token = login["access_token"].as_str().unwrap().to_string();

    let (s, _, v) = next
        .send(
            Method::POST,
            "/api/v1/me/consents",
            Some(&token),
            Some(json!({"privacy_policy_version": "2026-12-25"})),
        )
        .await;
    assert_eq!(
        (s, v["code"].as_str()),
        (
            StatusCode::UNPROCESSABLE_ENTITY,
            Some("consent_version_mismatch")
        )
    );

    for _ in 0..2 {
        let (s, _, v) = next
            .send(
                Method::POST,
                "/api/v1/me/consents",
                Some(&token),
                Some(json!({"privacy_policy_version": "2027-01-01"})),
            )
            .await;
        assert_eq!(s, StatusCode::CREATED);
        assert_eq!(v["privacy_policy_version"], "2027-01-01");
    }
    let (_, _, me) = next
        .send(Method::GET, "/api/v1/me", Some(&token), None)
        .await;
    assert_eq!(me["consent_required"], false);
    let (_, _, consents) = next
        .send(Method::GET, "/api/v1/me/consents", Some(&token), None)
        .await;
    assert_eq!(consents.as_array().unwrap().len(), 2);
}

#[tokio::test]
async fn login_and_errors() {
    let app = TestApp::seeded().await;
    let (s, _, v) = app
        .anon(
            Method::POST,
            "/auth/login",
            Some(json!({"login": "ALICE_TEST", "password": PASSWORD})),
        )
        .await;
    assert_eq!(s, StatusCode::OK);
    assert_eq!(v["user"]["pseudonym"], "alice_test");

    let (s1, h, v1) = app
        .anon(
            Method::POST,
            "/auth/login",
            Some(json!({"login": "alice_test", "password": "wrong-password-1"})),
        )
        .await;
    let (s2, _, v2) = app
        .anon(
            Method::POST,
            "/auth/login",
            Some(json!({"login": "nobody", "password": "wrong-password-1"})),
        )
        .await;
    assert_eq!(
        (s1, s2),
        (StatusCode::UNAUTHORIZED, StatusCode::UNAUTHORIZED)
    );
    assert_eq!(v1["code"], "invalid_credentials");
    assert_eq!(v1, v2);
    assert_eq!(h[header::CONTENT_TYPE], "application/problem+json");

    let (s, _, v) = app.anon(Method::GET, "/me", None).await;
    assert_eq!(
        (s, v["code"].as_str()),
        (StatusCode::UNAUTHORIZED, Some("unauthorized"))
    );
}

#[tokio::test]
async fn refresh_rotates_and_detects_reuse() {
    let app = TestApp::seeded().await;
    let (_, _, login) = app
        .anon(
            Method::POST,
            "/auth/login",
            Some(json!({"login": "alice_test", "password": PASSWORD})),
        )
        .await;
    let first = login["refresh_token"].as_str().unwrap().to_string();

    let (s, _, second) = app
        .anon(
            Method::POST,
            "/auth/refresh",
            Some(json!({"refresh_token": first})),
        )
        .await;
    assert_eq!(s, StatusCode::OK);
    let second_token = second["refresh_token"].as_str().unwrap().to_string();
    assert_ne!(first, second_token);

    app.state.clock.advance(Duration::seconds(11));
    let (s, _, v) = app
        .anon(
            Method::POST,
            "/auth/refresh",
            Some(json!({"refresh_token": first})),
        )
        .await;
    assert_eq!(
        (s, v["code"].as_str()),
        (StatusCode::UNAUTHORIZED, Some("refresh_reused"))
    );

    let (s, _, v) = app
        .anon(
            Method::POST,
            "/auth/refresh",
            Some(json!({"refresh_token": second_token})),
        )
        .await;
    assert_eq!(
        (s, v["code"].as_str()),
        (StatusCode::UNAUTHORIZED, Some("refresh_reused"))
    );

    let (s, _, v) = app
        .anon(
            Method::POST,
            "/auth/refresh",
            Some(json!({"refresh_token": "unknown"})),
        )
        .await;
    assert_eq!(
        (s, v["code"].as_str()),
        (StatusCode::UNAUTHORIZED, Some("refresh_invalid"))
    );
}

#[tokio::test]
async fn logout_revokes_family() {
    let app = TestApp::seeded().await;
    let (_, _, login) = app
        .anon(
            Method::POST,
            "/auth/login",
            Some(json!({"login": "alice_test", "password": PASSWORD})),
        )
        .await;
    let rt = login["refresh_token"].as_str().unwrap().to_string();
    let (s, _, _) = app
        .anon(
            Method::POST,
            "/auth/logout",
            Some(json!({"refresh_token": rt})),
        )
        .await;
    assert_eq!(s, StatusCode::NO_CONTENT);
    let (s, _, _) = app
        .anon(
            Method::POST,
            "/auth/logout",
            Some(json!({"refresh_token": "unknown"})),
        )
        .await;
    assert_eq!(s, StatusCode::NO_CONTENT);
    let (s, _, v) = app
        .anon(
            Method::POST,
            "/auth/refresh",
            Some(json!({"refresh_token": rt})),
        )
        .await;
    assert_eq!(
        (s, v["code"].as_str()),
        (StatusCode::UNAUTHORIZED, Some("refresh_reused"))
    );
}

#[tokio::test]
async fn access_token_expires() {
    let app = TestApp::with_args(&["--access-token-ttl-s", "1"]).await;
    let (_, body) = app.register("user_a").await;
    assert_eq!(body["expires_in"], 1);
    let token = body["access_token"].as_str().unwrap().to_string();
    let (s, _, _) = app
        .send(Method::GET, "/api/v1/me", Some(&token), None)
        .await;
    assert_eq!(s, StatusCode::OK);
    tokio::time::sleep(std::time::Duration::from_millis(2200)).await;
    let (s, _, v) = app
        .send(Method::GET, "/api/v1/me", Some(&token), None)
        .await;
    assert_eq!(
        (s, v["code"].as_str()),
        (StatusCode::UNAUTHORIZED, Some("token_expired"))
    );
}

#[tokio::test]
async fn auth_endpoints_are_rate_limited() {
    let app = TestApp::with_args(&["--auth-rate-limit-per-min", "3"]).await;
    for _ in 0..3 {
        let (s, _, _) = app
            .anon(
                Method::POST,
                "/auth/login",
                Some(json!({"login": "x_unknown", "password": "wrong-password-1"})),
            )
            .await;
        assert_eq!(s, StatusCode::UNAUTHORIZED);
    }
    let (s, h, v) = app
        .anon(
            Method::POST,
            "/auth/login",
            Some(json!({"login": "x_unknown", "password": "wrong-password-1"})),
        )
        .await;
    assert_eq!(
        (s, v["code"].as_str()),
        (StatusCode::TOO_MANY_REQUESTS, Some("rate_limited"))
    );
    assert!(h.contains_key(header::RETRY_AFTER));
}

#[tokio::test]
async fn refresh_and_logout_are_rate_limited_per_address() {
    let app = TestApp::with_args(&["--auth-rate-limit-per-min", "1"]).await;
    for path in ["/auth/refresh", "/auth/logout"] {
        for _ in 0..3 {
            let (s, _, _) = app
                .anon(
                    Method::POST,
                    path,
                    Some(json!({"refresh_token": "unknown"})),
                )
                .await;
            assert_ne!(s, StatusCode::TOO_MANY_REQUESTS, "{path}");
        }
    }
    for path in ["/auth/refresh", "/auth/logout"] {
        let (s, h, v) = app
            .anon(
                Method::POST,
                path,
                Some(json!({"refresh_token": "unknown"})),
            )
            .await;
        assert_eq!(
            (s, v["code"].as_str()),
            (StatusCode::TOO_MANY_REQUESTS, Some("rate_limited")),
            "{path}"
        );
        assert!(h.contains_key(header::RETRY_AFTER));
    }
}

#[tokio::test]
async fn the_default_auth_rate_limit_is_ten_per_minute() {
    use clap::Parser;
    let default = sauvbusard_server::config::Cli::try_parse_from(["sauvbusard-server"])
        .expect("config")
        .config
        .auth_rate_limit_per_min;
    assert_eq!(default, 10);
    let app = TestApp::with_args(&["--auth-rate-limit-per-min", &default.to_string()]).await;
    let attempt = || {
        app.anon(
            Method::POST,
            "/auth/login",
            Some(json!({"login": "x_unknown", "password": "wrong-password-1"})),
        )
    };
    for _ in 0..10 {
        let (s, _, _) = attempt().await;
        assert_eq!(s, StatusCode::UNAUTHORIZED);
    }
    let (s, _, _) = attempt().await;
    assert_eq!(s, StatusCode::TOO_MANY_REQUESTS);
}

#[tokio::test]
async fn change_password_revokes_refresh_tokens() {
    let app = TestApp::seeded().await;
    let (_, _, login) = app
        .anon(
            Method::POST,
            "/auth/login",
            Some(json!({"login": "alice_test", "password": PASSWORD})),
        )
        .await;
    let token = login["access_token"].as_str().unwrap().to_string();
    let rt = login["refresh_token"].as_str().unwrap().to_string();
    let (s, _, v) = app
        .send(
            Method::POST,
            "/api/v1/me/password",
            Some(&token),
            Some(json!({"current_password": "wrong-password-1", "new_password": "another-password-1"})),
        )
        .await;
    assert_eq!(
        (s, v["code"].as_str()),
        (StatusCode::UNAUTHORIZED, Some("invalid_credentials"))
    );
    let (s, _, v) = app
        .send(
            Method::POST,
            "/api/v1/me/password",
            Some(&token),
            Some(json!({"current_password": PASSWORD, "new_password": "another-password-1"})),
        )
        .await;
    assert_eq!(s, StatusCode::OK);
    assert!(v["refresh_token"].is_string());
    let (s, _, _) = app
        .anon(
            Method::POST,
            "/auth/refresh",
            Some(json!({"refresh_token": rt})),
        )
        .await;
    assert_eq!(s, StatusCode::UNAUTHORIZED);
    let (s, _, _) = app
        .anon(
            Method::POST,
            "/auth/login",
            Some(json!({"login": "alice_test", "password": "another-password-1"})),
        )
        .await;
    assert_eq!(s, StatusCode::OK);
}

#[tokio::test]
async fn reference_and_health_are_public() {
    let app = TestApp::new().await;
    let (s, _, h) = app.anon(Method::GET, "/health", None).await;
    assert_eq!(s, StatusCode::OK);
    assert_eq!(h["status"], "ok");
    assert_eq!(h["db"], "ok");
    let (s, _, r) = app.anon(Method::GET, "/reference", None).await;
    assert_eq!(s, StatusCode::OK);
    assert_eq!(r["privacy_contact_email"], "privacy@example.test");
    assert_eq!(
        r["data_controller"],
        "LPO Meurthe-et-Moselle, Meuse, Vosges (association locale LPO)"
    );
    assert_eq!(r["privacy_policy_version"], "2026-12-25");
    assert!(r.get("blur_grid_m").is_none());
    assert_eq!(r["wing_age_table"].as_array().unwrap().len(), 25);
    assert_eq!(
        r["nest_status_transitions"]["protected"],
        json!(["fledged", "failed_protected"])
    );
    assert_eq!(r["species"][0]["taxref_cd_nom"], 2887);
    assert_eq!(r["departements"].as_array().unwrap().len(), 96);
}

#[tokio::test]
async fn refresh_replay_within_grace_keeps_family_and_later_replay_revokes() {
    let app = TestApp::seeded().await;
    let (_, _, login) = app
        .anon(
            Method::POST,
            "/auth/login",
            Some(json!({"login": "alice_test", "password": PASSWORD})),
        )
        .await;
    let first = login["refresh_token"].as_str().unwrap().to_string();
    let refresh = |t: String| {
        let app = &app;
        async move {
            app.anon(
                Method::POST,
                "/auth/refresh",
                Some(json!({"refresh_token": t})),
            )
            .await
        }
    };

    let (s, _, second) = refresh(first.clone()).await;
    assert_eq!(s, StatusCode::OK);
    let second_token = second["refresh_token"].as_str().unwrap().to_string();

    app.state.clock.advance(Duration::seconds(2));
    let (s, _, replay) = refresh(first.clone()).await;
    assert_eq!(s, StatusCode::OK);
    let replay_token = replay["refresh_token"].as_str().unwrap().to_string();
    assert_ne!(replay_token, first);
    assert_ne!(replay_token, second_token);
    assert!(replay["access_token"].as_str().is_some());

    let (s, _, _) = refresh(replay_token.clone()).await;
    assert_eq!(s, StatusCode::OK);

    app.state.clock.advance(Duration::seconds(30));
    let (s, _, v) = refresh(first).await;
    assert_eq!(
        (s, v["code"].as_str()),
        (StatusCode::UNAUTHORIZED, Some("refresh_reused"))
    );
    let (s, _, v) = refresh(second_token).await;
    assert_eq!(
        (s, v["code"].as_str()),
        (StatusCode::UNAUTHORIZED, Some("refresh_reused"))
    );
}

#[tokio::test]
async fn an_oversized_login_is_refused_without_holding_a_lock_key() {
    let app = TestApp::new().await;
    let login = "x".repeat(200_000);
    let (s, _, v) = app
        .anon(
            Method::POST,
            "/auth/login",
            Some(json!({"login": login, "password": "wrong-password-1"})),
        )
        .await;
    assert_eq!(
        (s, v["code"].as_str()),
        (StatusCode::UNAUTHORIZED, Some("invalid_credentials"))
    );
    assert!(
        app.state
            .limiter
            .blocked(
                &format!("login-fail:{login}"),
                1,
                std::time::Duration::from_secs(900)
            )
            .is_none()
    );
}
