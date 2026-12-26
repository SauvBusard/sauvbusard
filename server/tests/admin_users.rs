mod common;

use axum::http::{Method, StatusCode};
use chrono::Duration;
use common::*;
use sauvbusard_server::domain::time;
use sauvbusard_server::routes::admin_users::{dead_condition, dead_cutoff};
use serde_json::{Value, json};

async fn user_id(app: &TestApp, pseudonym: &str) -> String {
    let (_, v) = app.register(pseudonym).await;
    v["user"]["id"].as_str().expect("id").to_string()
}

async fn active_user(app: &TestApp, pseudonym: &str) -> String {
    let (_, v) = app.register_active(pseudonym).await;
    v["user"]["id"].as_str().expect("id").to_string()
}

async fn put_status(app: &TestApp, id: &str, body: Value) -> (StatusCode, Value) {
    app.put(&format!("/admin/users/{id}/status"), ADMIN, body)
        .await
}

async fn freshen(app: &TestApp) {
    let recent = time::fmt(app.state.clock.now() - Duration::days(1));
    sqlx::query("UPDATE users SET created_at = ?1, last_seen_at = ?1, status_changed_at = ?1, last_sync_at = ?1")
        .bind(recent)
        .execute(&app.state.pool)
        .await
        .unwrap();
}

async fn count(app: &TestApp, action: &str, target: &str) -> i64 {
    sqlx::query_scalar("SELECT COUNT(*) FROM admin_events WHERE action = ? AND target_id = ?")
        .bind(action)
        .bind(target)
        .fetch_one(&app.state.pool)
        .await
        .unwrap()
}

async fn account_events(app: &TestApp, id: &str) -> Vec<String> {
    sqlx::query_scalar("SELECT kind FROM account_events WHERE user_id = ? ORDER BY at, rowid")
        .bind(id)
        .fetch_all(&app.state.pool)
        .await
        .unwrap()
}

fn pseudonyms(v: &Value) -> Vec<String> {
    v["items"]
        .as_array()
        .unwrap()
        .iter()
        .map(|u| u["pseudonym"].as_str().unwrap().to_string())
        .collect()
}

#[tokio::test]
async fn every_admin_route_requires_an_admin_with_a_two_factor_session() {
    let app = TestApp::seeded().await;
    let id = uid(1);
    let routes: Vec<(Method, String, Option<Value>)> = vec![
        (Method::GET, "/admin/summary".into(), None),
        (Method::GET, "/admin/users".into(), None),
        (
            Method::POST,
            "/admin/users/bulk".into(),
            Some(json!({"action": "approve", "user_ids": [id]})),
        ),
        (Method::GET, format!("/admin/users/{ALICE}"), None),
        (
            Method::DELETE,
            format!("/admin/users/{id}?mode=delete"),
            None,
        ),
        (
            Method::PUT,
            format!("/admin/users/{id}/status"),
            Some(json!({"status": "active"})),
        ),
        (Method::POST, format!("/admin/users/{id}/reset-code"), None),
        (Method::DELETE, format!("/admin/users/{id}/2fa"), None),
        (Method::GET, "/admin/storage".into(), None),
        (Method::GET, "/admin/health".into(), None),
        (Method::GET, "/admin/trash".into(), None),
        (Method::GET, "/admin/events".into(), None),
    ];
    let no_mfa = app.token_without_mfa(ADMIN);
    for (method, path, body) in routes {
        let (s, _, _) = app.anon(method.clone(), &path, body.clone()).await;
        assert_eq!(s, StatusCode::UNAUTHORIZED, "{path}");
        for user in [ALICE, COORD] {
            let t = app.token(user);
            let (s, _, v) = app.bearer(method.clone(), &path, &t, body.clone()).await;
            let code = if path == "/admin/trash" {
                "grade_insufficient"
            } else {
                "forbidden"
            };
            assert_eq!(
                (s, v["code"].as_str()),
                (StatusCode::FORBIDDEN, Some(code)),
                "{path}"
            );
        }
        let (s, _, v) = app
            .bearer(method.clone(), &path, &no_mfa, body.clone())
            .await;
        assert_eq!(
            (s, v["code"].as_str()),
            (StatusCode::FORBIDDEN, Some("mfa_enrolment_required")),
            "{path}"
        );
    }
    assert_eq!(app.count("SELECT COUNT(*) FROM admin_events").await, 0);
}

#[tokio::test]
async fn listing_filters_sorts_and_pages_on_the_server() {
    let app = TestApp::seeded().await;
    let c = user_id(&app, "carla_pending").await;
    let z = active_user(&app, "zoe_active").await;
    let b = active_user(&app, "bruno_active").await;
    sqlx::query("UPDATE users SET display_name = 'Zoé Fictive' WHERE id = ?")
        .bind(&z)
        .execute(&app.state.pool)
        .await
        .unwrap();
    app.insert_photo(&uid(5001), Some(OBS_BOB), None, &b).await;
    sqlx::query("UPDATE photos SET bytes = 5000 WHERE id = ?")
        .bind(uid(5001))
        .execute(&app.state.pool)
        .await
        .unwrap();

    let (s, v) = app.get("/admin/users?status=pending", ADMIN).await;
    assert_eq!(s, StatusCode::OK);
    assert_eq!(pseudonyms(&v), vec!["carla_pending"]);
    assert_eq!(v["items"][0]["id"], c);
    let (_, v) = app.get("/admin/users?role=admin", ADMIN).await;
    assert_eq!(pseudonyms(&v), vec!["admin_test"]);
    let (_, v) = app.get("/admin/users?q=ZOÉ", ADMIN).await;
    assert_eq!(pseudonyms(&v), Vec::<String>::new());
    let (_, v) = app.get("/admin/users?q=zo%C3%A9", ADMIN).await;
    assert_eq!(pseudonyms(&v), vec!["zoe_active"]);
    let (_, v) = app.get("/admin/users?q=_active", ADMIN).await;
    assert_eq!(pseudonyms(&v).len(), 2);
    let (_, v) = app.get("/admin/users?q=%25", ADMIN).await;
    assert!(pseudonyms(&v).is_empty());

    let (_, v) = app
        .get("/admin/users?sort=pseudonym&limit=500", ADMIN)
        .await;
    let sorted = pseudonyms(&v);
    let mut expected = sorted.clone();
    expected.sort_by_key(|p| p.to_lowercase());
    assert_eq!(sorted, expected);
    let (_, v) = app
        .get("/admin/users?sort=media_bytes&limit=1", ADMIN)
        .await;
    assert_eq!(pseudonyms(&v), vec!["bruno_active"]);
    assert_eq!(v["items"][0]["media_bytes"], 5000);

    for sort in ["created_at", "last_seen_at", "media_bytes", "pseudonym"] {
        let mut seen: Vec<String> = Vec::new();
        let mut cursor: Option<String> = None;
        loop {
            let path = match &cursor {
                Some(c) => format!("/admin/users?sort={sort}&limit=2&cursor={c}"),
                None => format!("/admin/users?sort={sort}&limit=2"),
            };
            let (s, v) = app.get(&path, ADMIN).await;
            assert_eq!(s, StatusCode::OK, "{sort}");
            seen.extend(pseudonyms(&v));
            match v["next_cursor"].as_str() {
                Some(c) => cursor = Some(c.to_string()),
                None => break,
            }
        }
        let mut unique = seen.clone();
        unique.sort();
        unique.dedup();
        assert_eq!(unique.len(), 7, "{sort}: {seen:?}");
        assert_eq!(seen.len(), 7, "{sort}");
    }
    for bad in [
        "sort=bogus",
        "status=bogus",
        "role=bogus",
        "dead=bogus",
        "limit=0",
        "limit=501",
        "cursor=!!",
    ] {
        let (s, _) = app.get(&format!("/admin/users?{bad}"), ADMIN).await;
        assert_eq!(s, StatusCode::UNPROCESSABLE_ENTITY, "{bad}");
    }
}

#[tokio::test]
async fn the_user_record_carries_activity_volumes_and_security_state() {
    let app = TestApp::seeded().await;
    app.insert_photo(&uid(5002), Some(OBS_PLAIN), None, ALICE)
        .await;
    app.insert_video(&uid(5003), OBS_PLAIN, ALICE, 1000, 50)
        .await;
    sqlx::query(
        "INSERT INTO sector_coordinators (sector_id, user_id) SELECT ?, id FROM users WHERE 0",
    )
    .bind(SECTOR)
    .execute(&app.state.pool)
    .await
    .unwrap();
    let (s, v) = app.get(&format!("/admin/users/{ALICE}"), ADMIN).await;
    assert_eq!(s, StatusCode::OK);
    assert_eq!(v["pseudonym"], "alice_test");
    assert_eq!(
        (v["observation_count"].as_i64(), v["nest_count"].as_i64()),
        (Some(3), Some(1))
    );
    assert_eq!(v["media_bytes"], 100 + 1050);
    assert_eq!(v["totp_enabled"], false);
    assert_eq!(v["coordinator_sector_ids"], json!([]));
    assert_eq!(v["deletion_due_at"], Value::Null);
    let (_, a) = app.get(&format!("/admin/users/{ADMIN}"), ADMIN).await;
    assert_eq!(a["totp_enabled"], true);
    let (_, c) = app.get(&format!("/admin/users/{COORD}"), ADMIN).await;
    assert_eq!(c["coordinator_sector_ids"], json!([SECTOR]));
    let (s, _) = app.get(&format!("/admin/users/{}", uid(404)), ADMIN).await;
    assert_eq!(s, StatusCode::NOT_FOUND);
}

#[tokio::test]
async fn approving_a_pending_account_opens_access_and_is_recorded_twice() {
    let app = TestApp::seeded().await;
    let (s, _, _) = app
        .anon(
            Method::POST,
            "/auth/register",
            Some(json!({
                "pseudonym": "nouveau_test",
                "password": PASSWORD,
                "first_name": "Prénom",
                "last_name": "Fictif",
                "email": "nouveau_test@example.test",
                "accepted_privacy_policy_version": app.state.config.privacy_policy_version,
                "accepted_terms_version": app.state.config.terms_version,
                "registration_note": "bénévole du groupe fictif",
            })),
        )
        .await;
    assert_eq!(s, StatusCode::CREATED);
    let id: String = sqlx::query_scalar("SELECT id FROM users WHERE pseudonym = 'nouveau_test'")
        .fetch_one(&app.state.pool)
        .await
        .unwrap();
    let (_, before) = app.get(&format!("/admin/users/{id}"), ADMIN).await;
    assert_eq!(before["registration_note"], "bénévole du groupe fictif");
    let (s, v) = put_status(&app, &id, json!({"status": "active"})).await;
    assert_eq!(s, StatusCode::OK, "{v}");
    assert_eq!(v["status"], "active");
    assert_eq!(v["registration_note"], Value::Null);
    assert!(v["status_changed_at"].is_string());
    assert_eq!(count(&app, "user_approved", &id).await, 1);
    assert_eq!(
        account_events(&app, &id).await,
        vec!["registered", "approved"]
    );
    let (s, _, login) = app.login("nouveau_test", PASSWORD).await;
    assert_eq!(s, StatusCode::OK);
    let t = login["access_token"].as_str().unwrap();
    let (s, _, _) = app.bearer(Method::GET, "/observations", t, None).await;
    assert_eq!(s, StatusCode::OK);
    let (s, v) = put_status(&app, &id, json!({"status": "active"})).await;
    assert_eq!(
        (s, v["code"].as_str()),
        (StatusCode::UNPROCESSABLE_ENTITY, Some("validation"))
    );
}

#[tokio::test]
async fn rejecting_keeps_sessions_suspending_revokes_them_both_keep_the_reason() {
    let app = TestApp::seeded().await;
    let pending = user_id(&app, "refuse_test").await;
    let (s, v) = put_status(
        &app,
        &pending,
        json!({"status": "rejected", "reason": "inconnu du groupe"}),
    )
    .await;
    assert_eq!(
        (s, v["status"].as_str(), v["status_reason"].as_str()),
        (StatusCode::OK, Some("rejected"), Some("inconnu du groupe"))
    );
    let (s, _, v) = app.login("refuse_test", PASSWORD).await;
    assert_eq!(
        (s, v["user"]["status_reason"].as_str()),
        (StatusCode::OK, Some("inconnu du groupe"))
    );
    assert_eq!(count(&app, "user_rejected", &pending).await, 1);

    let active = active_user(&app, "suspendu_test").await;
    let (_, login) = {
        let (s, _, v) = app.login("suspendu_test", PASSWORD).await;
        (s, v)
    };
    let refresh = login["refresh_token"].as_str().unwrap().to_string();
    let access = login["access_token"].as_str().unwrap().to_string();
    let (s, v) = put_status(
        &app,
        &active,
        json!({"status": "suspended", "reason": "  doublon  "}),
    )
    .await;
    assert_eq!(
        (s, v["status_reason"].as_str()),
        (StatusCode::OK, Some("doublon"))
    );
    let (s, _, v) = app
        .bearer(Method::GET, "/observations", &access, None)
        .await;
    assert_eq!(
        (s, v["code"].as_str()),
        (StatusCode::FORBIDDEN, Some("account_suspended"))
    );
    let (s, _, _) = app
        .anon(
            Method::POST,
            "/auth/refresh",
            Some(json!({"refresh_token": refresh})),
        )
        .await;
    assert_ne!(s, StatusCode::OK);
    assert_eq!(
        app.count(&format!(
            "SELECT COUNT(*) FROM refresh_tokens WHERE user_id = '{active}' AND revoked_at IS NULL"
        ))
        .await,
        0
    );
    let (s, v) = put_status(&app, &active, json!({"status": "suspended"})).await;
    assert_eq!(
        (s, v["code"].as_str()),
        (StatusCode::UNPROCESSABLE_ENTITY, Some("validation"))
    );

    let (s, v) = put_status(&app, &active, json!({"status": "active"})).await;
    assert_eq!(
        (s, v["status"].as_str(), v["status_reason"].clone()),
        (StatusCode::OK, Some("active"), Value::Null)
    );
    assert_eq!(count(&app, "user_reactivated", &active).await, 1);
    assert_eq!(count(&app, "user_suspended", &active).await, 1);
    assert_eq!(
        account_events(&app, &active).await,
        vec!["registered", "suspended", "reactivated"]
    );
    let detail: String =
        sqlx::query_scalar("SELECT detail FROM admin_events WHERE action = 'user_suspended'")
            .fetch_one(&app.state.pool)
            .await
            .unwrap();
    assert_eq!(
        serde_json::from_str::<Value>(&detail).unwrap(),
        json!({"reason": "doublon"})
    );
    let (s, _, _) = app.login("suspendu_test", PASSWORD).await;
    assert_eq!(s, StatusCode::OK);
}

#[tokio::test]
async fn status_changes_validate_input_and_refuse_acting_on_oneself() {
    let app = TestApp::seeded().await;
    let pending = user_id(&app, "valide_test").await;
    let (s, _) = put_status(&app, ADMIN, json!({"status": "suspended"})).await;
    assert_eq!(s, StatusCode::FORBIDDEN);
    let (s, _) = put_status(&app, &uid(404), json!({"status": "active"})).await;
    assert_eq!(s, StatusCode::NOT_FOUND);
    for body in [
        json!({"status": "pending"}),
        json!({"status": "bogus"}),
        json!({}),
        json!({"status": "rejected", "reason": "x".repeat(281)}),
        json!({"status": "rejected", "reason": 5}),
    ] {
        let (s, _) = put_status(&app, &pending, body.clone()).await;
        assert_eq!(s, StatusCode::UNPROCESSABLE_ENTITY, "{body}");
    }
    let (s, _) = put_status(
        &app,
        &pending,
        json!({"status": "rejected", "reason": "x".repeat(280)}),
    )
    .await;
    assert_eq!(s, StatusCode::OK);
    let (s, _) = put_status(&app, &pending, json!({"status": "suspended"})).await;
    assert_eq!(s, StatusCode::UNPROCESSABLE_ENTITY);
    let (s, v) = put_status(&app, &pending, json!({"status": "active"})).await;
    assert_eq!((s, v["status"].as_str()), (StatusCode::OK, Some("active")));
    assert_eq!(
        app.count("SELECT COUNT(*) FROM admin_events WHERE action = 'user_suspended'")
            .await,
        0
    );
}

#[tokio::test]
async fn a_reset_code_is_issued_once_shown_once_and_usable_to_recover() {
    let app = TestApp::seeded().await;
    let (s, _) = app
        .post(
            &format!("/admin/users/{ADMIN}/reset-code"),
            ADMIN,
            json!({}),
        )
        .await;
    assert_eq!(s, StatusCode::FORBIDDEN);
    let (s, _) = app
        .post(
            &format!("/admin/users/{}/reset-code", uid(404)),
            ADMIN,
            json!({}),
        )
        .await;
    assert_eq!(s, StatusCode::NOT_FOUND);
    let (s, v) = app
        .post(
            &format!("/admin/users/{ALICE}/reset-code"),
            ADMIN,
            json!({}),
        )
        .await;
    assert_eq!(s, StatusCode::CREATED);
    let code = v["code"].as_str().unwrap().to_string();
    assert_eq!(code.len(), 11);
    assert!(
        code.chars()
            .all(|c| c == '-' || c.is_ascii_uppercase() || ('2'..='7').contains(&c))
    );
    let expires = time::parse(v["expires_at"].as_str().unwrap()).unwrap();
    assert!(expires > app.state.clock.now() + Duration::minutes(29));
    assert!(expires <= app.state.clock.now() + Duration::minutes(30));
    assert_eq!(count(&app, "reset_code_issued", ALICE).await, 1);
    assert!(
        account_events(&app, ALICE)
            .await
            .contains(&"reset_code_issued".to_string())
    );
    let stored: String = sqlx::query_scalar("SELECT code_hash FROM reset_codes WHERE user_id = ?")
        .bind(ALICE)
        .fetch_one(&app.state.pool)
        .await
        .unwrap();
    assert!(!stored.contains(&code));
    let detail: String =
        sqlx::query_scalar("SELECT detail FROM admin_events WHERE action = 'reset_code_issued'")
            .fetch_one(&app.state.pool)
            .await
            .unwrap();
    assert!(!detail.contains(&code));

    let (s, v2) = app
        .post(
            &format!("/admin/users/{ALICE}/reset-code"),
            ADMIN,
            json!({}),
        )
        .await;
    assert_eq!(s, StatusCode::CREATED);
    assert_eq!(app.count("SELECT COUNT(*) FROM reset_codes").await, 1);
    let (s, _, _) = app
        .anon(
            Method::POST,
            "/auth/recover",
            Some(json!({"login": "alice_test", "code": code, "new_password": "brand-new-password-1"})),
        )
        .await;
    assert_eq!(s, StatusCode::UNAUTHORIZED);
    let (s, _, _) = app
        .anon(
            Method::POST,
            "/auth/recover",
            Some(json!({"login": "alice_test", "code": v2["code"], "new_password": "brand-new-password-1"})),
        )
        .await;
    assert_eq!(s, StatusCode::OK);
}

#[tokio::test]
async fn resetting_a_two_factor_secret_revokes_sessions_and_is_recorded() {
    let app = TestApp::seeded().await;
    let (s, _) = {
        let t = app.token(ADMIN);
        let (s, _, v) = app
            .bearer(
                Method::DELETE,
                &format!("/admin/users/{ADMIN}/2fa"),
                &t,
                None,
            )
            .await;
        (s, v)
    };
    assert_eq!(s, StatusCode::FORBIDDEN);
    let other = uid(6001);
    let (s, _) = {
        let t = app.token(ADMIN);
        let (s, _, v) = app
            .bearer(
                Method::DELETE,
                &format!("/admin/users/{other}/2fa"),
                &t,
                None,
            )
            .await;
        (s, v)
    };
    assert_eq!(s, StatusCode::NOT_FOUND);
    let (s, _, login) = app.login("alice_test", PASSWORD).await;
    assert_eq!(s, StatusCode::OK);
    assert!(login["refresh_token"].is_string());
    sqlx::query("UPDATE users SET totp_secret = 'v1:x', totp_enabled_at = '2026-01-01T00:00:00.000Z' WHERE id = ?")
        .bind(ALICE)
        .execute(&app.state.pool)
        .await
        .unwrap();
    assert_eq!(
        app.count(&format!(
            "SELECT COUNT(*) FROM refresh_tokens WHERE user_id = '{ALICE}' AND revoked_at IS NULL"
        ))
        .await,
        1
    );
    assert_eq!(
        app.delete(&format!("/admin/users/{ALICE}/2fa"), ADMIN)
            .await,
        StatusCode::NO_CONTENT
    );
    let (enabled, secret): (Option<String>, Option<String>) =
        sqlx::query_as("SELECT totp_enabled_at, totp_secret FROM users WHERE id = ?")
            .bind(ALICE)
            .fetch_one(&app.state.pool)
            .await
            .unwrap();
    assert_eq!((enabled, secret), (None, None));
    assert_eq!(
        app.count(&format!(
            "SELECT COUNT(*) FROM refresh_tokens WHERE user_id = '{ALICE}' AND revoked_at IS NULL"
        ))
        .await,
        0
    );
    assert_eq!(count(&app, "mfa_reset", ALICE).await, 1);
    assert!(
        account_events(&app, ALICE)
            .await
            .contains(&"mfa_reset_by_admin".to_string())
    );
}

#[tokio::test]
async fn deleting_an_account_applies_the_chosen_mode_immediately_and_is_audited() {
    let app = TestApp::seeded().await;
    let t = app.token(ADMIN);
    for path in [
        format!("/admin/users/{ALICE}"),
        format!("/admin/users/{ALICE}?mode=bogus"),
    ] {
        let (s, _, _) = app.bearer(Method::DELETE, &path, &t, None).await;
        assert_eq!(s, StatusCode::UNPROCESSABLE_ENTITY, "{path}");
    }
    assert_eq!(
        app.delete(&format!("/admin/users/{ADMIN}?mode=delete"), ADMIN)
            .await,
        StatusCode::FORBIDDEN
    );
    assert_eq!(
        app.delete(&format!("/admin/users/{}?mode=delete", uid(404)), ADMIN)
            .await,
        StatusCode::NOT_FOUND
    );
    assert_eq!(
        app.delete(&format!("/admin/users/{ALICE}?mode=anonymise"), ADMIN)
            .await,
        StatusCode::NO_CONTENT
    );
    assert_eq!(
        app.count(&format!("SELECT COUNT(*) FROM users WHERE id = '{ALICE}'"))
            .await,
        0
    );
    let (author, n) = sqlx::query_as::<_, (Option<String>, i64)>(
        "SELECT author_id, COUNT(*) FROM observations WHERE id = ?",
    )
    .bind(OBS_PLAIN)
    .fetch_one(&app.state.pool)
    .await
    .unwrap();
    assert_eq!((author, n), (None, 1));
    assert_eq!(count(&app, "user_deleted", ALICE).await, 1);

    let photo = uid(5004);
    app.insert_photo(&photo, Some(OBS_BOB), None, BOB).await;
    assert_eq!(
        app.delete(&format!("/admin/users/{BOB}?mode=delete"), ADMIN)
            .await,
        StatusCode::NO_CONTENT
    );
    assert_eq!(
        app.count("SELECT COUNT(*) FROM observations WHERE author_id IS NOT NULL")
            .await,
        0
    );
    assert_eq!(app.count("SELECT COUNT(*) FROM photos").await, 0);
    assert!(
        app.state
            .photos
            .get(&sauvbusard_server::photos::full_key(&photo))
            .await
            .unwrap()
            .is_none()
    );
    let detail: String = sqlx::query_scalar(
        "SELECT detail FROM admin_events WHERE action = 'user_deleted' AND target_id = ?",
    )
    .bind(BOB)
    .fetch_one(&app.state.pool)
    .await
    .unwrap();
    assert_eq!(
        serde_json::from_str::<Value>(&detail).unwrap(),
        json!({"mode": "delete"})
    );
}

#[tokio::test]
async fn bulk_actions_report_each_user_and_enforce_the_limits() {
    let app = TestApp::seeded().await;
    let a = user_id(&app, "lot_a").await;
    let b = user_id(&app, "lot_b").await;
    let c = active_user(&app, "lot_c").await;

    let bulk = |body: Value| {
        let app = &app;
        async move { app.post("/admin/users/bulk", ADMIN, body).await }
    };
    let (s, v) =
        bulk(json!({"action": "approve", "user_ids": [a, b, c, ADMIN, uid(404), a]})).await;
    assert_eq!(s, StatusCode::OK, "{v}");
    let results = v["results"].as_array().unwrap();
    assert_eq!(results.len(), 5);
    let by = |id: &str| results.iter().find(|r| r["user_id"] == id).unwrap().clone();
    assert_eq!(by(&a)["ok"], true);
    assert_eq!(by(&b)["ok"], true);
    assert_eq!(
        (by(&c)["ok"].clone(), by(&c)["error"]["code"].clone()),
        (json!(false), json!("validation"))
    );
    assert_eq!(by(ADMIN)["error"]["code"], "forbidden");
    assert_eq!(by(&uid(404))["error"]["code"], "not_found");
    assert_eq!(count(&app, "user_approved", &a).await, 1);
    assert_eq!(count(&app, "user_approved", &c).await, 0);
    assert_eq!(count(&app, "user_approved", ADMIN).await, 0);

    let (_, v) = bulk(json!({"action": "suspend", "user_ids": [a, b], "reason": "audit"})).await;
    assert!(
        v["results"]
            .as_array()
            .unwrap()
            .iter()
            .all(|r| r["ok"] == true)
    );
    let (_, v) = bulk(json!({"action": "reactivate", "user_ids": [a, c]})).await;
    assert_eq!(v["results"][0]["ok"], true);
    assert_eq!(v["results"][1]["ok"], false);
    let (_, v) = bulk(json!({"action": "reject", "user_ids": [uid(404)], "reason": "x"})).await;
    assert_eq!(v["results"][0]["error"]["code"], "not_found");
    let (_, v) = bulk(json!({"action": "delete_anonymise", "user_ids": [b]})).await;
    assert_eq!(v["results"][0]["ok"], true);
    assert_eq!(count(&app, "user_deleted", &b).await, 1);
    let (_, v) = bulk(json!({"action": "delete", "user_ids": [c]})).await;
    assert_eq!(v["results"][0]["ok"], true);
    assert_eq!(
        app.count(&format!(
            "SELECT COUNT(*) FROM users WHERE id IN ('{b}', '{c}')"
        ))
        .await,
        0
    );

    let max: Vec<String> = (0..200).map(|i| uid(10_000 + i)).collect();
    let (s, v) = bulk(json!({"action": "approve", "user_ids": max})).await;
    assert_eq!(s, StatusCode::OK);
    assert_eq!(v["results"].as_array().unwrap().len(), 200);
    let over: Vec<String> = (0..201).map(|i| uid(10_000 + i)).collect();
    let (s, v) = bulk(json!({"action": "approve", "user_ids": over})).await;
    assert_eq!(
        (s, v["code"].as_str()),
        (StatusCode::PAYLOAD_TOO_LARGE, Some("payload_too_large"))
    );
    for body in [
        json!({"action": "approve", "user_ids": []}),
        json!({"action": "explode", "user_ids": [a]}),
        json!({"action": "approve"}),
        json!({"action": "approve", "user_ids": [1]}),
        json!({"action": "reject", "user_ids": [a], "reason": "x".repeat(281)}),
    ] {
        let (s, _) = bulk(body.clone()).await;
        assert_eq!(s, StatusCode::UNPROCESSABLE_ENTITY, "{body}");
    }
}

#[tokio::test]
async fn dead_account_conditions_cut_exactly_at_their_thresholds() {
    let app = TestApp::seeded().await;
    let now = time::parse("2026-12-21T12:00:00.000Z").unwrap();
    let cases: [(&str, i64, &str); 3] = [
        (
            "inactive",
            365,
            "UPDATE users SET last_seen_at = ?1 WHERE id = ?2",
        ),
        (
            "pending_stale",
            14,
            "UPDATE users SET created_at = ?1, status = 'pending' WHERE id = ?2",
        ),
        (
            "never_synced",
            30,
            "UPDATE users SET status_changed_at = ?1, status = 'active', last_sync_at = NULL WHERE id = ?2",
        ),
    ];
    for (kind, days, update) in cases {
        let cutoff = dead_cutoff(kind, now);
        assert_eq!(cutoff, time::fmt(now - Duration::days(days)));
        let cond = dead_condition(kind).unwrap();
        for (offset_ms, dead) in [(1, false), (0, false), (-1, true)] {
            let stamp = time::fmt(now - Duration::days(days) + Duration::milliseconds(offset_ms));
            sqlx::query(update)
                .bind(&stamp)
                .bind(ALICE)
                .execute(&app.state.pool)
                .await
                .unwrap();
            let n: i64 = sqlx::query_scalar(sqlx::AssertSqlSafe(format!(
                "SELECT COUNT(*) FROM users WHERE id = '{ALICE}' AND {cond} ?"
            )))
            .bind(&cutoff)
            .fetch_one(&app.state.pool)
            .await
            .unwrap();
            assert_eq!(n == 1, dead, "{kind} at {offset_ms} ms");
        }
    }
}

#[tokio::test]
async fn dead_accounts_are_listed_and_counted_with_their_filters() {
    let app = TestApp::seeded().await;
    freshen(&app).await;
    let long_ago = time::fmt(app.state.clock.now() - Duration::days(400));
    let recent = time::fmt(app.state.clock.now() - Duration::days(1));
    let make = |pseudonym: &'static str,
                status: &'static str,
                created: String,
                seen: String,
                changed: Option<String>,
                synced: Option<String>| {
        let app = &app;
        async move {
            let id = user_id(app, pseudonym).await;
            sqlx::query("UPDATE users SET status = ?, created_at = ?, last_seen_at = ?, status_changed_at = ?, last_sync_at = ? WHERE id = ?")
                .bind(status)
                .bind(created)
                .bind(seen)
                .bind(changed)
                .bind(synced)
                .bind(&id)
                .execute(&app.state.pool)
                .await
                .unwrap();
            id
        }
    };
    let ghost = make(
        "fantome_test",
        "active",
        long_ago.clone(),
        long_ago.clone(),
        Some(long_ago.clone()),
        None,
    )
    .await;
    let stale = make(
        "attente_test",
        "pending",
        time::fmt(app.state.clock.now() - Duration::days(15)),
        recent.clone(),
        None,
        None,
    )
    .await;
    let fresh = make(
        "recent_test",
        "pending",
        time::fmt(app.state.clock.now() - Duration::days(13)),
        recent.clone(),
        None,
        None,
    )
    .await;
    let synced = make(
        "actif_test",
        "active",
        long_ago.clone(),
        recent.clone(),
        Some(long_ago.clone()),
        Some(recent.clone()),
    )
    .await;
    let _ = (fresh, synced);

    let (_, v) = app.get("/admin/users?dead=inactive", ADMIN).await;
    assert_eq!(pseudonyms(&v), vec!["fantome_test"]);
    let (_, v) = app.get("/admin/users?dead=pending_stale", ADMIN).await;
    assert_eq!(pseudonyms(&v), vec!["attente_test"]);
    assert_eq!(v["items"][0]["id"], stale);
    let (_, v) = app
        .get("/admin/users?dead=never_synced&sort=pseudonym", ADMIN)
        .await;
    let never = pseudonyms(&v);
    assert!(never.contains(&"fantome_test".to_string()));
    assert!(!never.contains(&"actif_test".to_string()));
    assert!(!never.contains(&"recent_test".to_string()));
    let (s, summary) = app.get("/admin/summary", ADMIN).await;
    assert_eq!(s, StatusCode::OK);
    assert_eq!(summary["dead_counts"]["inactive"], 1);
    assert_eq!(summary["dead_counts"]["pending_stale"], 1);
    assert_eq!(
        summary["dead_counts"]["never_synced"].as_i64().unwrap(),
        never.len() as i64
    );
    assert_eq!(summary["users_by_status"]["pending"], 2);
    assert_eq!(summary["pending_count"], 2);
    let oldest: String =
        sqlx::query_scalar("SELECT MIN(created_at) FROM users WHERE status = 'pending'")
            .fetch_one(&app.state.pool)
            .await
            .unwrap();
    assert_eq!(summary["oldest_pending_at"], oldest);
    sqlx::query("UPDATE users SET status = 'active' WHERE status = 'pending'")
        .execute(&app.state.pool)
        .await
        .unwrap();
    let (_, summary) = app.get("/admin/summary", ADMIN).await;
    assert_eq!(summary["oldest_pending_at"], Value::Null);
    let _ = ghost;
}
