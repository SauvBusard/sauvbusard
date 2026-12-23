mod common;

use axum::http::{Method, StatusCode};
use common::*;
use serde_json::{Value, json};

#[tokio::test]
async fn delete_account_anonymises_data() {
    let app = TestApp::seeded().await;
    sqlx::query(
        "INSERT OR REPLACE INTO nest_farmer_contacts (nest_id, contact, updated_at) VALUES (?, 'Ferme fictive, 00 00 00 00 00', '2026-01-01T00:00:00Z')",
    )
    .bind(NEST)
    .execute(&app.state.pool)
    .await
    .unwrap();
    let (s, _, v) = app
        .send(
            Method::DELETE,
            "/api/v1/me",
            Some(&app.token(ALICE)),
            Some(json!({"password": "wrong-password-1", "observations": "anonymise", "immediate": true})),
        )
        .await;
    assert_eq!(
        (s, v["code"].as_str()),
        (StatusCode::UNAUTHORIZED, Some("invalid_credentials"))
    );

    let (s, _, _) = app
        .send(
            Method::DELETE,
            "/api/v1/me",
            Some(&app.token(ALICE)),
            Some(json!({"password": PASSWORD, "observations": "anonymise", "immediate": true})),
        )
        .await;
    assert_eq!(s, StatusCode::NO_CONTENT);

    let (s, _) = app.get("/me", ALICE).await;
    assert_eq!(s, StatusCode::UNAUTHORIZED);
    let (s, o) = app.get(&format!("/observations/{OBS_PLAIN}"), BOB).await;
    assert_eq!(s, StatusCode::OK);
    assert_eq!(o["author_id"], Value::Null);
    assert_eq!(o["author_pseudonym"], Value::Null);
    let (_, n) = app.get(&format!("/nests/{NEST}"), COORD).await;
    assert_eq!(n["author_id"], Value::Null);
    assert_eq!(n["chicks"].as_array().unwrap().len(), 1);
    let (_, sens) = app
        .get(&format!("/observations/{OBS_SENSITIVE}"), BOB)
        .await;
    assert_eq!(sens["location_precision"], "exact");
    assert_eq!(sens["lat"], 48.69012);
    let (login, _, _) = app
        .anon(
            Method::POST,
            "/auth/login",
            Some(json!({"login": "alice_test", "password": PASSWORD})),
        )
        .await;
    assert_eq!(login, StatusCode::UNAUTHORIZED);
    let received: i64 = sqlx::query_scalar("SELECT COUNT(*) FROM endorsements WHERE user_id = ?")
        .bind(ALICE)
        .fetch_one(&app.state.pool)
        .await
        .unwrap();
    assert_eq!(received, 0);
    let consents: i64 = sqlx::query_scalar("SELECT COUNT(*) FROM consents WHERE user_id = ?")
        .bind(ALICE)
        .fetch_one(&app.state.pool)
        .await
        .unwrap();
    assert_eq!(consents, 0);
    let contacts: i64 =
        sqlx::query_scalar("SELECT COUNT(*) FROM nest_farmer_contacts WHERE nest_id = ?")
            .bind(NEST)
            .fetch_one(&app.state.pool)
            .await
            .unwrap();
    assert_eq!(contacts, 0);
}

#[tokio::test]
async fn delete_account_can_hard_delete_data_and_photos() {
    let app = TestApp::seeded().await;
    let t = app.token(ALICE);
    let pid = uid(7201);
    let r = app
        .upload_photo(ALICE, &pid, ("observation_id", OBS_PLAIN))
        .await;
    assert_eq!(r.status, StatusCode::CREATED);
    let file = app
        .dir
        .path()
        .join("photos/photos")
        .join(format!("{pid}.jpg"));
    assert!(file.exists());

    let (s, _, _) = app
        .send(
            Method::DELETE,
            "/api/v1/me",
            Some(&t),
            Some(json!({"password": PASSWORD, "observations": "delete", "immediate": true})),
        )
        .await;
    assert_eq!(s, StatusCode::NO_CONTENT);
    let (s, _) = app.get(&format!("/observations/{OBS_PLAIN}"), BOB).await;
    assert_eq!(s, StatusCode::NOT_FOUND);
    let (s, _) = app.get(&format!("/nests/{NEST}"), ADMIN).await;
    assert_eq!(s, StatusCode::NOT_FOUND);
    assert!(!file.exists());
    let leftovers: i64 = sqlx::query_scalar("SELECT (SELECT COUNT(*) FROM observations WHERE author_id IS NULL) + (SELECT COUNT(*) FROM nest_visits) + (SELECT COUNT(*) FROM nest_chicks) + (SELECT COUNT(*) FROM nest_farmer_contacts)")
        .fetch_one(&app.state.pool)
        .await
        .unwrap();
    assert_eq!(leftovers, 0);
    let (_, bob) = app.get("/observations?mine=true", BOB).await;
    assert_eq!(bob["items"].as_array().unwrap().len(), 3);
}

#[tokio::test]
async fn patch_me_and_pseudonym_uniqueness() {
    let app = TestApp::seeded().await;
    let t = app.token(ALICE);
    let (s, _, v) = app
        .send(
            Method::PATCH,
            "/api/v1/me",
            Some(&t),
            Some(json!({"pseudonym": "BOB_TEST"})),
        )
        .await;
    assert_eq!(
        (s, v["code"].as_str()),
        (StatusCode::CONFLICT, Some("pseudonym_taken"))
    );
    let (s, _, v) = app
        .send(
            Method::PATCH,
            "/api/v1/me",
            Some(&t),
            Some(json!({"pseudonym": "alice_new", "display_name": null, "locale": "en"})),
        )
        .await;
    assert_eq!(s, StatusCode::OK);
    assert_eq!(
        (
            v["pseudonym"].as_str(),
            v["display_name"].is_null(),
            v["locale"].as_str()
        ),
        (Some("alice_new"), true, Some("en"))
    );
    let (s, _, _) = app
        .send(
            Method::PATCH,
            "/api/v1/me",
            Some(&t),
            Some(json!({"locale": "de"})),
        )
        .await;
    assert_eq!(s, StatusCode::UNPROCESSABLE_ENTITY);
}

#[tokio::test]
async fn cli_seed_is_idempotent() {
    let app = TestApp::seeded().await;
    app.seed().await;
    let n: i64 = sqlx::query_scalar("SELECT COUNT(*) FROM observations")
        .fetch_one(&app.state.pool)
        .await
        .unwrap();
    assert_eq!(n, 6);
}
