mod common;

use axum::http::{Method, StatusCode};
use common::*;
use sauvbusard_server::auth::token;
use serde_json::{Value, json};

fn pattern_ok(code: &str) -> bool {
    let parts: Vec<&str> = code.split('-').collect();
    parts.len() == 3
        && parts
            .iter()
            .all(|p| p.len() == 4 && p.bytes().all(|b| matches!(b, b'a'..=b'z' | b'2'..=b'7')))
}

#[tokio::test]
async fn register_creates_pending_account_with_recovery_codes() {
    let app = TestApp::seeded().await;
    let (s, _, v) = app
        .anon(
            Method::POST,
            "/auth/register",
            Some(json!({
                "pseudonym": "nouveau_test",
                "password": PASSWORD,
                "display_name": "Nouveau Fictif",
                "registration_note": "bénévole du groupe fictif",
                "first_name": "Nouveau",
                "last_name": "Fictif",
                "email": "nouveau@example.test",
                "accepted_privacy_policy_version": "2026-12-25", "accepted_terms_version": "2026-12-21",
            })),
        )
        .await;
    assert_eq!(s, StatusCode::CREATED);
    let codes = v["recovery_codes"].as_array().expect("codes");
    assert_eq!(codes.len(), 10);
    assert!(codes.iter().all(|c| pattern_ok(c.as_str().unwrap())));
    assert_eq!(v["user"]["status"], "pending");
    assert_eq!(v["user"]["recovery_codes_remaining"], 10);
    assert_eq!(v["user"]["totp_enabled"], false);
    assert_eq!(v["user"]["pending_approvals"], Value::Null);
    assert_eq!(v["user"]["email"], "nouveau@example.test");
    let id = v["user"]["id"].as_str().unwrap();

    let stored: Vec<String> =
        sqlx::query_scalar("SELECT code_hash FROM recovery_codes WHERE user_id = ?")
            .bind(id)
            .fetch_all(&app.state.pool)
            .await
            .unwrap();
    assert_eq!(stored.len(), 10);
    for c in codes {
        let plain = c.as_str().unwrap().replace('-', "");
        assert!(stored.iter().all(|h| !h.contains(&plain) && h.len() == 64));
    }
    let note: Option<String> =
        sqlx::query_scalar("SELECT registration_note FROM users WHERE id = ?")
            .bind(id)
            .fetch_one(&app.state.pool)
            .await
            .unwrap();
    assert_eq!(note.as_deref(), Some("bénévole du groupe fictif"));

    let (s, v) = app.register("NOUVEAU_TEST").await;
    assert_eq!(
        (s, v["code"].as_str()),
        (StatusCode::CONFLICT, Some("pseudonym_taken"))
    );
    let (s, _, v) = app
        .anon(
            Method::POST,
            "/auth/register",
            Some(json!({
                "pseudonym": "note_trop_longue",
                "password": PASSWORD,
                "registration_note": "x".repeat(281),
                "accepted_privacy_policy_version": "2026-12-25", "accepted_terms_version": "2026-12-21",
            })),
        )
        .await;
    assert_eq!(s, StatusCode::UNPROCESSABLE_ENTITY);
    assert_eq!(v["errors"][0]["field"], "registration_note");
}

#[tokio::test]
async fn registration_can_be_closed() {
    let app = TestApp::with_args(&["--registration-open", "false"]).await;
    let (s, v) = app.register("ferme_test").await;
    assert_eq!(
        (s, v["code"].as_str()),
        (StatusCode::SERVICE_UNAVAILABLE, Some("registration_closed"))
    );
    let (_, _, r) = app.anon(Method::GET, "/reference", None).await;
    assert_eq!(r["registration_open"], false);
    assert_eq!(r["trash_days"], 90);
    assert_eq!(r["account_deletion_grace_days"], 28);
}

#[tokio::test]
async fn pending_is_blocked_until_approved_then_suspension_is_immediate() {
    let app = TestApp::seeded().await;
    let (_, body) = app.register("attente_test").await;
    let id = body["user"]["id"].as_str().unwrap().to_string();
    let token = body["access_token"].as_str().unwrap().to_string();
    let refresh = body["refresh_token"].as_str().unwrap().to_string();

    for path in ["/me", "/me/consents", "/me/export", "/me/security-events"] {
        let (s, _, _) = app.bearer(Method::GET, path, &token, None).await;
        assert_eq!(s, StatusCode::OK, "{path}");
    }
    for (method, path) in [
        (Method::GET, "/observations"),
        (Method::GET, "/nests"),
        (Method::GET, "/sync/pull"),
        (Method::GET, &format!("/users/{ALICE}")),
    ] {
        let (s, _, v) = app.bearer(method, path, &token, None).await;
        assert_eq!(s, StatusCode::FORBIDDEN, "{path}");
        assert_eq!(v["code"], "account_pending", "{path}");
    }
    let (s, _, v) = app
        .bearer(
            Method::POST,
            "/sync/push",
            &token,
            Some(json!({"observations": [obs(&uid(9001), "2026-06-01T10:00:00Z")]})),
        )
        .await;
    assert_eq!(
        (s, v["code"].as_str()),
        (StatusCode::FORBIDDEN, Some("account_pending"))
    );
    let (s, _, _) = app.anon(Method::GET, "/reference", None).await;
    assert_eq!(s, StatusCode::OK);
    for path in ["/stats/summary", "/exports/observations.csv", "/sectors"] {
        let (s, _, v) = app.bearer(Method::GET, path, &token, None).await;
        assert_eq!(
            (s, v["code"].as_str()),
            (StatusCode::FORBIDDEN, Some("account_pending")),
            "{path}"
        );
    }

    app.set_status(&id, "active").await;
    let (s, _, _) = app.bearer(Method::GET, "/observations", &token, None).await;
    assert_eq!(s, StatusCode::OK);
    let (s, _, v) = app
        .bearer(
            Method::POST,
            "/sync/push",
            &token,
            Some(json!({"observations": [obs(&uid(9001), "2026-06-01T10:00:00Z")]})),
        )
        .await;
    assert_eq!(s, StatusCode::OK);
    assert_eq!(v["results"][0]["status"], "applied");
    let synced: Option<String> = sqlx::query_scalar("SELECT last_sync_at FROM users WHERE id = ?")
        .bind(&id)
        .fetch_one(&app.state.pool)
        .await
        .unwrap();
    assert!(synced.is_some());

    app.set_status(&id, "suspended").await;
    let (s, _, v) = app.bearer(Method::GET, "/observations", &token, None).await;
    assert_eq!(
        (s, v["code"].as_str()),
        (StatusCode::FORBIDDEN, Some("account_suspended"))
    );
    let (s, _, v) = app.bearer(Method::GET, "/me", &token, None).await;
    assert_eq!(
        (s, v["code"].as_str()),
        (StatusCode::FORBIDDEN, Some("account_suspended"))
    );
    let (s, _, v) = app.login("attente_test", PASSWORD).await;
    assert_eq!(
        (s, v["code"].as_str()),
        (StatusCode::FORBIDDEN, Some("account_suspended"))
    );
    let (s, _, v) = app.login("attente_test", "wrong-password-1").await;
    assert_eq!(
        (s, v["code"].as_str()),
        (StatusCode::UNAUTHORIZED, Some("invalid_credentials"))
    );
    let (s, _, v) = app
        .anon(
            Method::POST,
            "/auth/refresh",
            Some(json!({"refresh_token": refresh})),
        )
        .await;
    assert_eq!(
        (s, v["code"].as_str()),
        (StatusCode::FORBIDDEN, Some("account_suspended"))
    );
    let live: i64 = sqlx::query_scalar(
        "SELECT COUNT(*) FROM refresh_tokens WHERE user_id = ? AND revoked_at IS NULL",
    )
    .bind(&id)
    .fetch_one(&app.state.pool)
    .await
    .unwrap();
    assert_eq!(live, 0);

    app.set_status(&id, "rejected").await;
    let (s, _, v) = app.login("attente_test", PASSWORD).await;
    assert_eq!(
        (s, v["user"]["status"].as_str()),
        (StatusCode::OK, Some("rejected"))
    );
    let rejected_token = v["access_token"].as_str().unwrap().to_string();
    let (s, _, v) = app
        .bearer(Method::GET, "/observations", &rejected_token, None)
        .await;
    assert_eq!(
        (s, v["code"].as_str()),
        (StatusCode::FORBIDDEN, Some("account_rejected"))
    );

    app.set_status(&id, "active").await;
    let (s, _, v) = app.login("attente_test", PASSWORD).await;
    assert_eq!(s, StatusCode::OK);
    assert_eq!(v["user"]["status"], "active");
}

#[tokio::test]
async fn role_is_reread_from_the_database() {
    let app = TestApp::seeded().await;
    let t = app.token(COORD);
    let (s, _, _) = app
        .bearer(Method::GET, &format!("/nests/{NEST}"), &t, None)
        .await;
    assert_eq!(s, StatusCode::OK);
    let (_, _, before) = app
        .bearer(Method::GET, &format!("/nests/{NEST}"), &t, None)
        .await;
    assert_eq!(
        before["farmer_contact"],
        "agriculteur-fictif@example.test 00 00 00 00 00"
    );
    sqlx::query("UPDATE users SET role = 'observer' WHERE id = ?")
        .bind(COORD)
        .execute(&app.state.pool)
        .await
        .unwrap();
    let (_, _, nest) = app
        .bearer(Method::GET, &format!("/nests/{NEST}"), &t, None)
        .await;
    assert_eq!(nest["farmer_contact"], Value::Null);
    assert_eq!(nest["location_precision"], "exact");
}

#[tokio::test]
async fn admin_routes_require_a_2fa_session() {
    let app = TestApp::seeded().await;
    let secret = SECRET.as_bytes();
    let plain = token::issue_access(secret, ADMIN, "admin", false, "", 900).unwrap();
    let mfa = app.token(ADMIN);
    let observer = app.token(ALICE);
    let geometry = json!({"type": "Polygon", "coordinates": [[[5.9, 48.5], [6.5, 48.5], [6.5, 48.9], [5.9, 48.9], [5.9, 48.5]]]});
    let requests: Vec<(Method, String, Option<Value>)> = vec![
        (Method::GET, "/admin/audit".into(), None),
        (
            Method::PUT,
            format!("/admin/users/{ALICE}/role"),
            Some(json!({"role": "observer"})),
        ),
        (
            Method::POST,
            "/sectors".into(),
            Some(json!({"name": "Secteur fictif", "geometry": geometry})),
        ),
        (
            Method::PUT,
            format!("/sectors/{SECTOR}"),
            Some(json!({"name": "Autre", "geometry": geometry})),
        ),
        (Method::DELETE, format!("/sectors/{SECTOR}"), None),
    ];
    for (method, path, body) in &requests {
        let (s, _, v) = app.bearer(method.clone(), path, &plain, body.clone()).await;
        assert_eq!(
            (s, v["code"].as_str()),
            (StatusCode::FORBIDDEN, Some("mfa_enrolment_required")),
            "{path}"
        );
        let (s, _, v) = app
            .bearer(method.clone(), path, &observer, body.clone())
            .await;
        assert_eq!(
            (s, v["code"].as_str()),
            (StatusCode::FORBIDDEN, Some("forbidden")),
            "{path}"
        );
    }
    let (s, _, _) = app.bearer(Method::GET, "/admin/audit", &mfa, None).await;
    assert_eq!(s, StatusCode::OK);
    let (s, _, _) = app
        .bearer(
            Method::PUT,
            &format!("/admin/users/{ALICE}/role"),
            &mfa,
            Some(json!({"role": "observer"})),
        )
        .await;
    assert_eq!(s, StatusCode::OK);

    sqlx::query("UPDATE users SET totp_secret = NULL, totp_enabled_at = NULL WHERE id = ?")
        .bind(ADMIN)
        .execute(&app.state.pool)
        .await
        .unwrap();
    let (s, _, v) = app.bearer(Method::GET, "/admin/audit", &mfa, None).await;
    assert_eq!(
        (s, v["code"].as_str()),
        (StatusCode::FORBIDDEN, Some("mfa_enrolment_required"))
    );
}

#[tokio::test]
async fn role_and_sector_changes_are_journaled_and_admin_cannot_demote_self() {
    let app = TestApp::seeded().await;
    let (s, v) = app
        .put(
            &format!("/admin/users/{ADMIN}/role"),
            ADMIN,
            json!({"role": "observer"}),
        )
        .await;
    assert_eq!(
        (s, v["code"].as_str()),
        (StatusCode::UNPROCESSABLE_ENTITY, Some("validation"))
    );
    let (s, _) = app
        .put(
            &format!("/admin/users/{BOB}/role"),
            ADMIN,
            json!({"role": "confirmed_observer", "sector_ids": [SECTOR]}),
        )
        .await;
    assert_eq!(s, StatusCode::OK);
    let actions: Vec<String> = sqlx::query_scalar("SELECT action FROM admin_events ORDER BY at")
        .fetch_all(&app.state.pool)
        .await
        .unwrap();
    assert_eq!(actions, ["role_changed"]);
    let kinds: Vec<String> =
        sqlx::query_scalar("SELECT kind FROM account_events WHERE user_id = ?")
            .bind(BOB)
            .fetch_all(&app.state.pool)
            .await
            .unwrap();
    assert_eq!(kinds, ["role_changed"]);
    let (_, events) = app.get("/me/security-events", BOB).await;
    assert_eq!(events[0]["kind"], "role_changed");
    assert_eq!(events[0]["by_admin"], true);
}

#[tokio::test]
async fn me_reports_pending_approvals_to_admins_only() {
    let app = TestApp::seeded().await;
    app.register("un_test").await;
    app.register("deux_test").await;
    let (_, me) = app.get("/me", ADMIN).await;
    assert_eq!(me["pending_approvals"], 2);
    assert_eq!(me["totp_enabled"], true);
    assert_eq!(me["status"], "active");
    let (_, me) = app.get("/me", ALICE).await;
    assert_eq!(me["pending_approvals"], Value::Null);
    assert_eq!(me["video_bytes_used"], 0);
}

#[tokio::test]
async fn pending_approvals_drops_as_soon_as_an_account_is_decided() {
    let app = TestApp::seeded().await;
    app.register("un_test").await;
    let (_, me) = app.get("/me", ADMIN).await;
    assert_eq!(me["pending_approvals"], 1);
    let (_, users) = app.get("/admin/users?status=pending", ADMIN).await;
    let id = users["items"][0]["id"].as_str().unwrap().to_owned();
    let (status, _) = app
        .put(
            &format!("/admin/users/{id}/status"),
            ADMIN,
            json!({"status": "rejected", "reason": "Carte illisible"}),
        )
        .await;
    assert_eq!(status, 200);
    let (_, me) = app.get("/me", ADMIN).await;
    assert_eq!(me["pending_approvals"], 0);
}
