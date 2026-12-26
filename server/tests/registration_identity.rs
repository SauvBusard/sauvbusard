mod common;

use axum::http::{Method, StatusCode};
use chrono::{Duration, Utc};
use common::*;
use sauvbusard_server::domain::time;
use sauvbusard_server::retention;
use serde_json::{Value, json};

fn register_body(app: &TestApp, pseudonym: &str, identity: Value) -> Value {
    let mut body = json!({
        "pseudonym": pseudonym,
        "password": PASSWORD,
        "accepted_privacy_policy_version": app.state.config.privacy_policy_version,
        "accepted_terms_version": app.state.config.terms_version,
    });
    for (k, v) in identity.as_object().unwrap() {
        body[k] = v.clone();
    }
    body
}

fn fields(v: &Value) -> Vec<String> {
    let mut out: Vec<String> = v["errors"]
        .as_array()
        .unwrap()
        .iter()
        .map(|e| e["field"].as_str().unwrap().to_string())
        .collect();
    out.sort();
    out
}

async fn pending_with_session(app: &TestApp, pseudonym: &str) -> (String, String) {
    let (s, v) = app.register(pseudonym).await;
    assert_eq!(s, StatusCode::CREATED, "{v}");
    (
        v["user"]["id"].as_str().unwrap().to_string(),
        v["access_token"].as_str().unwrap().to_string(),
    )
}

#[tokio::test]
async fn registration_requires_first_name_last_name_and_a_valid_unique_email() {
    let app = TestApp::seeded().await;
    let (s, _, v) = app
        .anon(
            Method::POST,
            "/auth/register",
            Some(register_body(&app, "sans_identite", json!({}))),
        )
        .await;
    assert_eq!(
        (s, v["code"].as_str()),
        (StatusCode::UNPROCESSABLE_ENTITY, Some("validation"))
    );
    assert_eq!(fields(&v), vec!["email", "first_name", "last_name"]);

    for bad in [
        "sans-arobase.example.test",
        "a@b",
        "a@@example.test",
        "@example.test",
        "a b@example.test",
        "a@.example.test",
        "a@example.test.",
        "a@example..test",
    ] {
        let (s, _, v) = app
            .anon(
                Method::POST,
                "/auth/register",
                Some(register_body(
                    &app,
                    "email_faux",
                    json!({"first_name": "Camille", "last_name": "Fictif", "email": bad}),
                )),
            )
            .await;
        assert_eq!(s, StatusCode::UNPROCESSABLE_ENTITY, "{bad}");
        assert_eq!(fields(&v), vec!["email"], "{bad}");
    }
    let long = format!("{}@example.test", "a".repeat(250));
    let (s, _, v) = app
        .anon(
            Method::POST,
            "/auth/register",
            Some(register_body(
                &app,
                "trop_long",
                json!({"first_name": "x".repeat(65), "last_name": "   ", "email": long}),
            )),
        )
        .await;
    assert_eq!(s, StatusCode::UNPROCESSABLE_ENTITY);
    assert_eq!(fields(&v), vec!["email", "first_name", "last_name"]);
    assert_eq!(app.count("SELECT COUNT(*) FROM users WHERE pseudonym IN ('sans_identite', 'email_faux', 'trop_long')").await, 0);

    let (s, _, v) = app
        .anon(
            Method::POST,
            "/auth/register",
            Some(register_body(
                &app,
                "camille_test",
                json!({"first_name": "  Camille ", "last_name": "Fictif", "email": " Camille.Fictif@Example.test "}),
            )),
        )
        .await;
    assert_eq!(s, StatusCode::CREATED, "{v}");
    assert_eq!(v["user"]["first_name"], "Camille");
    assert_eq!(v["user"]["last_name"], "Fictif");
    assert_eq!(v["user"]["email"], "Camille.Fictif@Example.test");

    let (s, _, v) = app
        .anon(
            Method::POST,
            "/auth/register",
            Some(register_body(
                &app,
                "autre_test",
                json!({"first_name": "Autre", "last_name": "Fictif", "email": "camille.fictif@example.TEST"}),
            )),
        )
        .await;
    assert_eq!(
        (s, v["code"].as_str()),
        (StatusCode::CONFLICT, Some("email_taken"))
    );
    assert_eq!(
        app.count("SELECT COUNT(*) FROM users WHERE pseudonym = 'autre_test'")
            .await,
        0
    );
}

#[tokio::test]
async fn identity_is_shown_to_the_person_and_to_admins_only() {
    let app = TestApp::seeded().await;
    let (id, token) = pending_with_session(&app, "identite_test").await;
    let (s, _, me) = app.bearer(Method::GET, "/me", &token, None).await;
    assert_eq!(s, StatusCode::OK);
    assert_eq!(me["email"], "identite_test@example.test");
    assert_eq!(me["first_name"], "Prénom");

    let (s, admin_view) = app.get(&format!("/admin/users/{id}"), ADMIN).await;
    assert_eq!(s, StatusCode::OK);
    assert_eq!(admin_view["first_name"], "Prénom");
    assert_eq!(admin_view["last_name"], "Fictif");
    assert_eq!(admin_view["email"], "identite_test@example.test");
    assert_eq!(admin_view["resubmitted_at"], Value::Null);

    let (s, list) = app
        .get("/admin/users?q=identite_test%40example", ADMIN)
        .await;
    assert_eq!(s, StatusCode::OK);
    assert_eq!(list["items"][0]["id"], id.as_str());

    let (s, _) = app.get(&format!("/admin/users/{id}"), ALICE).await;
    assert_eq!(s, StatusCode::FORBIDDEN);

    app.set_status(&id, "active").await;
    let (s, profile) = app.get(&format!("/users/{id}"), ALICE).await;
    assert_eq!(s, StatusCode::OK, "{profile}");
    let text = profile.to_string();
    assert!(!text.contains("identite_test@example.test"), "{text}");
    assert!(profile.get("first_name").is_none() && profile.get("last_name").is_none());
    assert!(profile.get("email").is_none());

    let (s, h, body) = app
        .send_raw(Method::GET, "/api/v1/me/export", Some(&token), None)
        .await;
    assert_eq!(s, StatusCode::OK, "{h:?}");
    let export: Value = serde_json::from_slice(&body).unwrap();
    assert_eq!(export["user"]["email"], "identite_test@example.test");
    assert_eq!(export["user"]["last_name"], "Fictif");
}

#[tokio::test]
async fn the_person_corrects_identity_with_patch_me() {
    let app = TestApp::seeded().await;
    let (_, token) = pending_with_session(&app, "patch_test").await;
    pending_with_session(&app, "deja_pris").await;
    let patch = |body: Value| {
        let app = &app;
        let token = token.clone();
        async move { app.bearer(Method::PATCH, "/me", &token, Some(body)).await }
    };
    let (s, _, v) =
        patch(json!({"first_name": "Dominique", "email": "dominique@example.test"})).await;
    assert_eq!(s, StatusCode::OK, "{v}");
    assert_eq!(v["first_name"], "Dominique");
    assert_eq!(v["last_name"], "Fictif");
    assert_eq!(v["email"], "dominique@example.test");

    let (s, _, v) = patch(json!({"email": "DEJA_PRIS@example.test"})).await;
    assert_eq!(
        (s, v["code"].as_str()),
        (StatusCode::CONFLICT, Some("email_taken"))
    );
    let (s, _, v) = patch(json!({"last_name": null, "email": "pas-une-adresse"})).await;
    assert_eq!(s, StatusCode::UNPROCESSABLE_ENTITY);
    assert_eq!(fields(&v), vec!["email", "last_name"]);
    let (_, _, me) = app.bearer(Method::GET, "/me", &token, None).await;
    assert_eq!(me["email"], "dominique@example.test");
    assert_eq!(me["last_name"], "Fictif");
}

#[tokio::test]
async fn rejection_needs_a_reason_and_keeps_the_session_on_the_rejected_screen() {
    let app = TestApp::seeded().await;
    let (id, token) = pending_with_session(&app, "refus_test").await;
    for reason in [json!(null), json!("   ")] {
        let (s, v) = app
            .put(
                &format!("/admin/users/{id}/status"),
                ADMIN,
                json!({"status": "rejected", "reason": reason}),
            )
            .await;
        assert_eq!(s, StatusCode::UNPROCESSABLE_ENTITY, "{v}");
        assert_eq!(fields(&v), vec!["reason"]);
    }
    let (s, v) = app
        .post(
            "/admin/users/bulk",
            ADMIN,
            json!({"action": "reject", "user_ids": [id]}),
        )
        .await;
    assert_eq!(s, StatusCode::UNPROCESSABLE_ENTITY, "{v}");
    assert_eq!(app.status_of(&id).await, "pending");

    let (s, v) = app
        .put(
            &format!("/admin/users/{id}/status"),
            ADMIN,
            json!({"status": "rejected", "reason": "Carte d'adhérent illisible"}),
        )
        .await;
    assert_eq!(s, StatusCode::OK, "{v}");

    let (s, _, me) = app.bearer(Method::GET, "/me", &token, None).await;
    assert_eq!(s, StatusCode::OK);
    assert_eq!(me["status"], "rejected");
    assert_eq!(me["status_reason"], "Carte d'adhérent illisible");
    let (s, _, v) = app.bearer(Method::GET, "/observations", &token, None).await;
    assert_eq!(
        (s, v["code"].as_str(), v["detail"].as_str()),
        (
            StatusCode::FORBIDDEN,
            Some("account_rejected"),
            Some("Carte d'adhérent illisible")
        )
    );

    let (s, _, login) = app.login("refus_test", PASSWORD).await;
    assert_eq!(s, StatusCode::OK, "{login}");
    assert_eq!(login["user"]["status"], "rejected");
    assert_eq!(login["user"]["status_reason"], "Carte d'adhérent illisible");
    let refresh = login["refresh_token"].as_str().unwrap();
    let (s, _, v) = app
        .anon(
            Method::POST,
            "/auth/refresh",
            Some(json!({"refresh_token": refresh})),
        )
        .await;
    assert_eq!(s, StatusCode::OK, "{v}");
}

#[tokio::test]
async fn a_rejected_person_resubmits_and_the_account_is_pending_again() {
    let app = TestApp::seeded().await;
    let (id, token) = pending_with_session(&app, "renvoi_test").await;
    pending_with_session(&app, "occupe_test").await;

    let resubmit = |body: Value| {
        let app = &app;
        let token = token.clone();
        async move {
            app.bearer(Method::POST, "/me/registration", &token, Some(body))
                .await
        }
    };
    let good = json!({
        "first_name": "Alix",
        "last_name": "Testeur",
        "email": "alix.testeur@example.test",
        "display_name": "Alix T.",
        "registration_note": "Adhérent fictif, carte renouvelée",
    });
    let (s, _, v) = resubmit(good.clone()).await;
    assert_eq!(
        (s, v["code"].as_str()),
        (StatusCode::UNPROCESSABLE_ENTITY, Some("invalid_transition"))
    );

    let (s, _) = app
        .put(
            &format!("/admin/users/{id}/status"),
            ADMIN,
            json!({"status": "rejected", "reason": "Nom inconnu du groupe"}),
        )
        .await;
    assert_eq!(s, StatusCode::OK);

    let (s, _, v) = resubmit(json!({"first_name": "Alix"})).await;
    assert_eq!(s, StatusCode::UNPROCESSABLE_ENTITY);
    assert_eq!(fields(&v), vec!["email", "last_name"]);
    let mut taken = good.clone();
    taken["email"] = json!("OCCUPE_TEST@example.test");
    let (s, _, v) = resubmit(taken).await;
    assert_eq!(
        (s, v["code"].as_str()),
        (StatusCode::CONFLICT, Some("email_taken"))
    );
    let mut pseudo = good.clone();
    pseudo["pseudonym"] = json!("occupe_test");
    let (s, _, v) = resubmit(pseudo).await;
    assert_eq!(
        (s, v["code"].as_str()),
        (StatusCode::CONFLICT, Some("pseudonym_taken"))
    );
    assert_eq!(app.status_of(&id).await, "rejected");

    let mut renamed = good.clone();
    renamed["pseudonym"] = json!("renvoi_corrige");
    let (s, _, me) = resubmit(renamed).await;
    assert_eq!(s, StatusCode::OK, "{me}");
    assert_eq!(me["status"], "pending");
    assert_eq!(me["status_reason"], Value::Null);
    assert_eq!(me["pseudonym"], "renvoi_corrige");
    assert_eq!(me["first_name"], "Alix");
    assert_eq!(me["display_name"], "Alix T.");

    let (_, admin_view) = app.get(&format!("/admin/users/{id}"), ADMIN).await;
    assert_eq!(admin_view["status"], "pending");
    assert_eq!(admin_view["email"], "alix.testeur@example.test");
    assert_eq!(
        admin_view["registration_note"],
        "Adhérent fictif, carte renouvelée"
    );
    assert!(admin_view["resubmitted_at"].is_string());
    let (_, pending) = app.get("/admin/users?status=pending", ADMIN).await;
    assert!(
        pending["items"]
            .as_array()
            .unwrap()
            .iter()
            .any(|u| u["id"] == id.as_str())
    );
    let kinds: Vec<String> =
        sqlx::query_scalar("SELECT kind FROM account_events WHERE user_id = ? ORDER BY at, rowid")
            .bind(&id)
            .fetch_all(&app.state.pool)
            .await
            .unwrap();
    assert_eq!(
        kinds,
        vec!["registered", "rejected", "registration_resubmitted"]
    );
    let (s, _, events) = app
        .bearer(Method::GET, "/me/security-events", &token, None)
        .await;
    assert_eq!(s, StatusCode::OK);
    assert_eq!(events[0]["kind"], "registration_resubmitted");

    let (s, _, v) = resubmit(good).await;
    assert_eq!(s, StatusCode::UNPROCESSABLE_ENTITY, "{v}");

    let (s, v) = app
        .put(
            &format!("/admin/users/{id}/status"),
            ADMIN,
            json!({"status": "active"}),
        )
        .await;
    assert_eq!(s, StatusCode::OK, "{v}");
}

#[tokio::test]
async fn resubmission_restarts_the_pending_clock_and_erasure_removes_identity() {
    let app = TestApp::seeded().await;
    let (id, token) = pending_with_session(&app, "horloge_test").await;
    let old = time::fmt(Utc::now() - Duration::days(40));
    sqlx::query("UPDATE users SET created_at = ?, status = 'rejected', status_reason = 'motif', status_changed_at = ? WHERE id = ?")
        .bind(&old)
        .bind(time::fmt(Utc::now() - Duration::days(1)))
        .bind(&id)
        .execute(&app.state.pool)
        .await
        .unwrap();
    let (s, _, v) = app
        .bearer(
            Method::POST,
            "/me/registration",
            &token,
            Some(json!({"first_name": "Prénom", "last_name": "Fictif", "email": "horloge@example.test"})),
        )
        .await;
    assert_eq!(s, StatusCode::OK, "{v}");
    retention::purge(&app.state.pool, app.state.photos.as_ref())
        .await
        .unwrap();
    assert_eq!(app.status_of(&id).await, "pending");

    sqlx::query("UPDATE users SET resubmitted_at = ? WHERE id = ?")
        .bind(&old)
        .bind(&id)
        .execute(&app.state.pool)
        .await
        .unwrap();
    let report = retention::purge(&app.state.pool, app.state.photos.as_ref())
        .await
        .unwrap();
    assert_eq!(report.pending_accounts, 1);
    assert_eq!(
        app.count("SELECT COUNT(*) FROM users WHERE email = 'horloge@example.test'")
            .await,
        0
    );
}

#[tokio::test]
async fn migration_0029_keeps_accounts_and_security_events() {
    let dir = tempfile::tempdir().expect("tempdir");
    let pool = sauvbusard_server::db::connect(&format!("sqlite://{}/old.db", dir.path().display()))
        .await
        .expect("db");
    sqlx::migrate!("./migrations")
        .run_to(28, &pool)
        .await
        .expect("migrate to 0028");
    sqlx::query("INSERT INTO users (id, pseudonym, password_hash, role, status, created_at, updated_at, last_seen_at) VALUES ('u-old', 'ancien_compte', 'x', 'observer', 'pending', '2026-01-01T00:00:00.000Z', '2026-01-01T00:00:00.000Z', '2026-01-01T00:00:00.000Z')")
        .execute(&pool)
        .await
        .expect("user");
    sqlx::query("INSERT INTO account_events (id, user_id, kind, at, token_name, token_action) VALUES ('e1', 'u-old', 'token_write', '2026-01-02T00:00:00.000Z', 'script', 'update')")
        .execute(&pool)
        .await
        .expect("event");
    sauvbusard_server::db::migrate(&pool)
        .await
        .expect("migrate to latest");
    let row: (Option<String>, Option<String>, Option<String>) =
        sqlx::query_as("SELECT first_name, last_name, email FROM users WHERE id = 'u-old'")
            .fetch_one(&pool)
            .await
            .unwrap();
    assert_eq!(row, (None, None, None));
    let kept: (String, String, String) =
        sqlx::query_as("SELECT kind, token_name, token_action FROM account_events WHERE id = 'e1'")
            .fetch_one(&pool)
            .await
            .unwrap();
    assert_eq!(
        kept,
        ("token_write".into(), "script".into(), "update".into())
    );
    sqlx::query("INSERT INTO account_events (id, user_id, kind, at) VALUES ('e2', 'u-old', 'registration_resubmitted', '2026-01-03T00:00:00.000Z')")
        .execute(&pool)
        .await
        .expect("new kind");
    sqlx::query("INSERT INTO users (id, pseudonym, password_hash, role, status, created_at, updated_at, last_seen_at, email) VALUES ('u-a', 'compte_a', 'x', 'observer', 'pending', 'x', 'x', 'x', 'meme@example.test')")
        .execute(&pool)
        .await
        .expect("first email");
    let duplicate = sqlx::query("INSERT INTO users (id, pseudonym, password_hash, role, status, created_at, updated_at, last_seen_at, email) VALUES ('u-b', 'compte_b', 'x', 'observer', 'pending', 'x', 'x', 'x', 'MEME@example.test')")
        .execute(&pool)
        .await;
    assert!(duplicate.is_err());
    let too_long = sqlx::query("UPDATE users SET first_name = ? WHERE id = 'u-a'")
        .bind("x".repeat(65))
        .execute(&pool)
        .await;
    assert!(too_long.is_err());
}
