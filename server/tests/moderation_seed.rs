mod common;

use axum::http::{Method, StatusCode};
use common::*;
use sauvbusard_server::photos::{full_key, thumb_key};
use sauvbusard_server::seed;
use serde_json::{Value, json};
use std::path::{Path, PathBuf};

const QA_PASSWORD: &str = "Busard-QA-2026!";

fn qa_dir() -> PathBuf {
    Path::new(env!("CARGO_MANIFEST_DIR")).join("../qa/seed")
}

fn ids() -> Value {
    serde_json::from_slice(&std::fs::read(qa_dir().join("ids.json")).unwrap()).unwrap()
}

async fn seeded_qa() -> (TestApp, String, Value) {
    let app = TestApp::new().await;
    let doc: Value =
        serde_json::from_slice(&std::fs::read(qa_dir().join("dataset.json")).unwrap()).unwrap();
    let summary = seed::run_in(&app.state, &doc, &qa_dir())
        .await
        .expect("seed");
    (app, summary, ids())
}

async fn login_token(app: &TestApp, pseudonym: &str) -> String {
    let (s, _, v) = app.login(pseudonym, QA_PASSWORD).await;
    assert_eq!(s, StatusCode::OK, "{pseudonym}: {v}");
    v["access_token"].as_str().unwrap().to_string()
}

#[tokio::test]
async fn the_v2_dataset_loads_with_rules_consents_dates_photo_and_reports() {
    let (app, summary, ids) = seeded_qa().await;
    assert!(
        summary.ends_with("photos=1 reports=2 field_days=4"),
        "{summary}"
    );

    let me = |pseudonym: &'static str| {
        let app = &app;
        async move {
            let t = login_token(app, pseudonym).await;
            let (s, _, v) = app.bearer(Method::GET, "/me", &t, None).await;
            assert_eq!(s, StatusCode::OK, "{v}");
            v
        }
    };
    let alice = me("obs_alice").await;
    assert_eq!(
        (
            alice["terms_required"].clone(),
            alice["consent_required"].clone()
        ),
        (json!(false), json!(false))
    );
    let regles = me("obs_regles").await;
    assert_eq!(regles["terms_required"], true);
    assert_eq!(regles["accepted_terms_version"], "2026-01-01");
    assert_eq!(regles["consent_required"], false);
    let ancien = me("obs_ancien").await;
    assert_eq!(ancien["consent_required"], true);
    assert_eq!(ancien["accepted_privacy_policy_version"], "2025-01-01");
    assert_eq!(ancien["terms_required"], false);

    let changed: Option<String> =
        sqlx::query_scalar("SELECT status_changed_at FROM users WHERE id = ?")
            .bind(ids["USER_REFUSE"].as_str().unwrap())
            .fetch_one(&app.state.pool)
            .await
            .unwrap();
    assert_eq!(changed.as_deref(), Some("2026-06-12T10:00:00.000Z"));

    let photo = ids["PHOTO_BRUNO_1"].as_str().unwrap();
    let (w, h, bytes, author, parent): (i64, i64, i64, String, String) = sqlx::query_as(
        "SELECT width, height, bytes, author_id, observation_id FROM photos WHERE id = ?",
    )
    .bind(photo)
    .fetch_one(&app.state.pool)
    .await
    .unwrap();
    assert!(w > 0 && h > 0 && bytes > 0);
    assert_eq!(author, ids["USER_BRUNO"].as_str().unwrap());
    assert_eq!(parent, ids["OBS_BRUNO_PUBLIC"].as_str().unwrap());
    assert!(
        app.state
            .photos
            .get(&full_key(photo))
            .await
            .unwrap()
            .is_some()
    );
    assert!(
        app.state
            .photos
            .get(&thumb_key(photo))
            .await
            .unwrap()
            .is_some()
    );

    let rows: Vec<(String, String, String, String, String)> = sqlx::query_as("SELECT reporter_id, target_type, target_id, target_author_id, status FROM reports ORDER BY created_at")
        .fetch_all(&app.state.pool)
        .await
        .unwrap();
    assert_eq!(rows.len(), 2);
    for (r, (reporter, kind, target, target_author, status)) in rows
        .iter()
        .zip(["USER_TEMOIN1", "USER_TEMOIN2"])
        .map(|(a, b)| (b, a))
    {
        assert_eq!(reporter, ids[r].as_str().unwrap());
        assert_eq!(
            (kind.as_str(), target.as_str(), status.as_str()),
            ("photo", photo, "open")
        );
        assert_eq!(target_author, ids["USER_BRUNO"].as_str().unwrap());
    }
}

#[tokio::test]
async fn the_third_report_of_the_seeded_photo_hides_it_end_to_end() {
    let (app, _, ids) = seeded_qa().await;
    let photo = ids["PHOTO_BRUNO_1"].as_str().unwrap();
    let alice = login_token(&app, "obs_alice").await;
    let novice = login_token(&app, "obs_novice").await;
    let bruno = login_token(&app, "obs_bruno").await;
    let (s, _, v) = app.login("admin_dan", QA_PASSWORD).await;
    assert_eq!((s, &v["mfa_required"]), (StatusCode::OK, &json!(true)));
    assert_eq!(app.photo_status(photo, &alice).await, StatusCode::OK);
    let (s, _) = app
        .report_as(&alice, &uid(1), "photo", photo, "inappropriate")
        .await;
    assert_eq!(s, StatusCode::CREATED);
    assert_eq!(
        app.photo_status(photo, &novice).await,
        StatusCode::NOT_FOUND
    );
    assert_eq!(app.photo_status(photo, &alice).await, StatusCode::NOT_FOUND);
    assert_eq!(app.photo_status(photo, &bruno).await, StatusCode::OK);
}

#[tokio::test]
async fn seeding_twice_changes_nothing() {
    let (app, _, _) = seeded_qa().await;
    let doc: Value =
        serde_json::from_slice(&std::fs::read(qa_dir().join("dataset.json")).unwrap()).unwrap();
    let again = seed::run_in(&app.state, &doc, &qa_dir())
        .await
        .expect("seed");
    assert!(
        again.contains("users=0") && again.ends_with("photos=0 reports=0 field_days=0"),
        "{again}"
    );
    assert_eq!(app.count("SELECT COUNT(*) FROM photos").await, 1);
    assert_eq!(app.count("SELECT COUNT(*) FROM reports").await, 2);
}
