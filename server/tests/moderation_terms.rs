mod common;

use axum::http::{Method, StatusCode};
use common::*;
use serde_json::{Value, json};

const TERMS: &str = "2026-12-21";

async fn register_body(app: &TestApp, body: Value) -> (StatusCode, Value) {
    let (s, _, v) = app.anon(Method::POST, "/auth/register", Some(body)).await;
    (s, v)
}

#[tokio::test]
async fn registration_requires_the_current_rules_version() {
    let app = TestApp::new().await;
    let base = json!({
        "pseudonym": "nouveau_test",
        "password": PASSWORD,
        "first_name": "Prénom",
        "last_name": "Fictif",
        "email": "nouveau_test@example.test",
        "accepted_privacy_policy_version": app.state.config.privacy_policy_version,
    });
    let (s, v) = register_body(&app, base.clone()).await;
    assert_eq!(
        (s, v["code"].as_str(), v["errors"][0]["field"].as_str()),
        (
            StatusCode::UNPROCESSABLE_ENTITY,
            Some("validation"),
            Some("accepted_terms_version")
        )
    );
    let mut wrong = base.clone();
    wrong["accepted_terms_version"] = json!("1999-01-01");
    let (s, v) = register_body(&app, wrong).await;
    assert_eq!(
        (s, v["code"].as_str()),
        (
            StatusCode::UNPROCESSABLE_ENTITY,
            Some("consent_version_mismatch")
        )
    );
    assert_eq!(app.count("SELECT COUNT(*) FROM users").await, 0);
    let mut ok = base;
    ok["accepted_terms_version"] = json!(TERMS);
    let (s, v) = register_body(&app, ok).await;
    assert_eq!(s, StatusCode::CREATED);
    assert_eq!(v["user"]["accepted_terms_version"], TERMS);
    assert_eq!(v["user"]["terms_required"], false);
    assert_eq!(app.count("SELECT COUNT(*) FROM terms_acceptances").await, 1);
}

#[tokio::test]
async fn reference_publishes_rules_version_contact_delay_and_reasons() {
    let app = TestApp::new().await;
    let (s, _, v) = app.anon(Method::GET, "/reference", None).await;
    assert_eq!(s, StatusCode::OK);
    assert_eq!(v["terms_version"], TERMS);
    assert_eq!(v["support_contact"], "privacy@example.test");
    assert_eq!(v["moderation_response_hours"], 24);
    let codes: Vec<&str> = v["report_reasons"]
        .as_array()
        .unwrap()
        .iter()
        .map(|r| r["code"].as_str().unwrap())
        .collect();
    assert_eq!(
        codes,
        [
            "inappropriate",
            "harassment",
            "personal_data",
            "false_data",
            "spam",
            "other"
        ]
    );
    assert!(
        v["report_reasons"]
            .as_array()
            .unwrap()
            .iter()
            .all(|r| r["label_fr"].as_str().is_some_and(|l| !l.is_empty()))
    );

    let custom = TestApp::with_args(&["--support-contact", "support@example.test"]).await;
    let (_, _, v) = custom.anon(Method::GET, "/reference", None).await;
    assert_eq!(v["support_contact"], "support@example.test");
    assert_eq!(v["privacy_contact_email"], "privacy@example.test");
}

#[tokio::test]
async fn writes_are_refused_until_the_rules_are_accepted() {
    let app = TestApp::seeded().await;
    sqlx::query("DELETE FROM terms_acceptances WHERE user_id = ?")
        .bind(ALICE)
        .execute(&app.state.pool)
        .await
        .unwrap();
    let (_, me) = app.get("/me", ALICE).await;
    assert_eq!(me["terms_required"], true);
    assert_eq!(me["accepted_terms_version"], Value::Null);

    let refused = |s: StatusCode, v: &Value| {
        assert_eq!(
            (s, v["code"].as_str(), v["detail"].as_str()),
            (
                StatusCode::FORBIDDEN,
                Some("forbidden"),
                Some("terms_required")
            ),
            "{v}"
        );
    };
    let new_obs = obs(&uid(9001), "2026-06-01T10:00:00Z");
    let (s, v) = app.post("/observations", ALICE, new_obs.clone()).await;
    refused(s, &v);
    let (s, v) = app
        .put(&format!("/observations/{OBS_PLAIN}"), ALICE, new_obs)
        .await;
    refused(s, &v);
    let (s, v) = app
        .post("/nests", ALICE, nest(&uid(9002), "2026-06-01T10:00:00Z"))
        .await;
    refused(s, &v);
    let (s, v) = app
        .post(
            "/sync/push",
            ALICE,
            json!({"observations": [obs(&uid(9003), "2026-06-01T10:00:00Z")]}),
        )
        .await;
    refused(s, &v);
    let (s, v) = app
        .post(
            "/reports",
            ALICE,
            json!({"id": uid(9004), "target_type": "observation", "target_id": OBS_BOB, "reason": "spam"}),
        )
        .await;
    refused(s, &v);
    let t = app.token(ALICE);
    let (s, _, v) = app
        .send_raw(
            Method::POST,
            "/api/v1/photos",
            Some(&t),
            Some(("multipart/form-data; boundary=x".into(), b"--x--".to_vec())),
        )
        .await;
    assert_eq!(s, StatusCode::FORBIDDEN, "{}", String::from_utf8_lossy(&v));

    let (s, _) = app.get("/observations", ALICE).await;
    assert_eq!(s, StatusCode::OK);
    assert_eq!(
        app.delete(&format!("/observations/{OBS_PLAIN}"), ALICE)
            .await,
        StatusCode::NO_CONTENT
    );
    assert_eq!(
        app.count("SELECT COUNT(*) FROM observations WHERE id LIKE '%009%'")
            .await,
        0
    );

    let (s, v) = app
        .post(
            "/me/terms",
            ALICE,
            json!({"accepted_terms_version": "1999-01-01"}),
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
        let (s, _) = app
            .post("/me/terms", ALICE, json!({"accepted_terms_version": TERMS}))
            .await;
        assert_eq!(s, StatusCode::NO_CONTENT);
    }
    assert_eq!(
        app.count(&format!(
            "SELECT COUNT(*) FROM terms_acceptances WHERE user_id = '{ALICE}'"
        ))
        .await,
        1
    );
    let (_, me) = app.get("/me", ALICE).await;
    assert_eq!(me["terms_required"], false);
    assert_eq!(me["accepted_terms_version"], TERMS);
    let (s, _) = app
        .post(
            "/observations",
            ALICE,
            obs(&uid(9001), "2026-06-01T10:00:00Z"),
        )
        .await;
    assert_eq!(s, StatusCode::CREATED);
}

#[tokio::test]
async fn a_new_rules_version_asks_everybody_again_without_touching_the_privacy_consent() {
    let app = TestApp::seeded().await;
    let next = app.reconfigured(&["--terms-version", "2027-02-01"]);
    let (_, me) = next.get("/me", BOB).await;
    assert_eq!(me["terms_required"], true);
    assert_eq!(me["accepted_terms_version"], TERMS);
    assert_eq!(me["consent_required"], false);
    let (s, v) = next
        .post(
            "/observations",
            BOB,
            obs(&uid(9010), "2026-06-01T10:00:00Z"),
        )
        .await;
    assert_eq!(
        (s, v["detail"].as_str()),
        (StatusCode::FORBIDDEN, Some("terms_required"))
    );
    let (s, _) = next
        .post("/me/terms", BOB, json!({"accepted_terms_version": TERMS}))
        .await;
    assert_eq!(s, StatusCode::UNPROCESSABLE_ENTITY);
    let (s, _) = next
        .post(
            "/me/terms",
            BOB,
            json!({"accepted_terms_version": "2027-02-01"}),
        )
        .await;
    assert_eq!(s, StatusCode::NO_CONTENT);
    let (_, me) = next.get("/me", BOB).await;
    assert_eq!(me["accepted_terms_version"], "2027-02-01");
    assert_eq!(me["terms_required"], false);
    let (s, _) = next
        .post(
            "/observations",
            BOB,
            obs(&uid(9010), "2026-06-01T10:00:00Z"),
        )
        .await;
    assert_eq!(s, StatusCode::CREATED);
}

#[tokio::test]
async fn a_pending_account_can_accept_the_rules_but_not_write() {
    let app = TestApp::new().await;
    let (_, v) = app.register("attente_test").await;
    let id = v["user"]["id"].as_str().unwrap().to_string();
    let token = v["access_token"].as_str().unwrap().to_string();
    sqlx::query("DELETE FROM terms_acceptances")
        .execute(&app.state.pool)
        .await
        .unwrap();
    let (s, _, _) = app
        .bearer(
            Method::POST,
            "/me/terms",
            &token,
            Some(json!({"accepted_terms_version": TERMS})),
        )
        .await;
    assert_eq!(s, StatusCode::NO_CONTENT);
    assert_eq!(
        app.count(&format!(
            "SELECT COUNT(*) FROM terms_acceptances WHERE user_id = '{id}'"
        ))
        .await,
        1
    );
    let (s, _, v) = app
        .bearer(
            Method::POST,
            "/reports",
            &token,
            Some(
                json!({"id": uid(1), "target_type": "user", "target_id": uid(2), "reason": "spam"}),
            ),
        )
        .await;
    assert_eq!(
        (s, v["code"].as_str()),
        (StatusCode::FORBIDDEN, Some("account_pending"))
    );
}
