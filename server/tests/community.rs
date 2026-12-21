mod common;

use axum::http::{Method, StatusCode};
use common::*;
use sauvbusard_server::domain::reference::{round3, wilson};
use serde_json::{Value, json};

async fn register_eligible(app: &TestApp, n: u32) -> (String, String) {
    let (_, body) = app
        .register(&format!("voter{n}@example.test"), &format!("voter_{n}"))
        .await;
    let id = body["user"]["id"].as_str().unwrap().to_string();
    let token = body["access_token"].as_str().unwrap().to_string();
    for i in 0..3 {
        let oid = uid(40000 + n * 10 + i);
        let (s, _, _) = app
            .send(
                Method::POST,
                "/api/v1/observations",
                Some(&token),
                Some(obs(&oid, "2026-06-01T10:00:00Z")),
            )
            .await;
        assert_eq!(s, StatusCode::CREATED);
    }
    sqlx::query("UPDATE users SET created_at = '2026-01-01T00:00:00.000Z' WHERE id = ?")
        .bind(&id)
        .execute(&app.state.pool)
        .await
        .unwrap();
    (id, token)
}

#[tokio::test]
async fn votes_count_only_for_eligible_voters_and_score_is_wilson() {
    let app = TestApp::seeded().await;
    let path = format!("/observations/{OBS_SENSITIVE}/vote");

    let (s, v) = app.put(&path, ALICE, json!({"value": 1})).await;
    assert_eq!(
        (s, v["code"].as_str()),
        (StatusCode::FORBIDDEN, Some("own_observation"))
    );

    let (_, newbie) = app.register("newbie@example.test", "newbie_user").await;
    let nt = newbie["access_token"].as_str().unwrap().to_string();
    let (s, _, v) = app
        .send(
            Method::PUT,
            &format!("/api/v1{path}"),
            Some(&nt),
            Some(json!({"value": -1})),
        )
        .await;
    assert_eq!(s, StatusCode::OK);
    assert_eq!(v["counted"], false);
    assert_eq!(v["votes_down"], 0);
    assert_eq!(v["my_vote"], -1);

    let (_, v) = app
        .get(&format!("/observations/{OBS_SENSITIVE}"), COORD)
        .await;
    assert_eq!(
        (v["votes_up"].as_i64(), v["votes_down"].as_i64()),
        (Some(1), Some(0))
    );
    assert_eq!(v["score"], round3(wilson(1, 0)));

    let (s, v) = app.put(&path, COORD, json!({"value": 1})).await;
    assert_eq!(s, StatusCode::OK);
    assert_eq!(v["counted"], false);

    let (_, t1) = register_eligible(&app, 1).await;
    let (s, _, v) = app
        .send(
            Method::PUT,
            &format!("/api/v1{path}"),
            Some(&t1),
            Some(json!({"value": 1})),
        )
        .await;
    assert_eq!(s, StatusCode::OK);
    assert_eq!(v["counted"], true);
    assert_eq!(
        (v["votes_up"].as_i64(), v["votes_down"].as_i64()),
        (Some(2), Some(0))
    );
    assert_eq!(v["score"], round3(wilson(2, 0)));

    let (s, _, v) = app
        .send(
            Method::PUT,
            &format!("/api/v1{path}"),
            Some(&t1),
            Some(json!({"value": -1})),
        )
        .await;
    assert_eq!(s, StatusCode::OK);
    assert_eq!(
        (v["votes_up"].as_i64(), v["votes_down"].as_i64()),
        (Some(1), Some(1))
    );
    let (s, _, v) = app
        .send(Method::DELETE, &format!("/api/v1{path}"), Some(&t1), None)
        .await;
    assert_eq!(s, StatusCode::OK);
    assert_eq!(v["my_vote"], Value::Null);
    assert_eq!(v["votes_down"], 0);

    let (s, v) = app.put(&path, BOB, json!({"value": 2})).await;
    assert_eq!(
        (s, v["code"].as_str()),
        (StatusCode::UNPROCESSABLE_ENTITY, Some("validation"))
    );
    let (s, _) = app
        .put(
            &format!("/observations/{}/vote", uid(5)),
            BOB,
            json!({"value": 1}),
        )
        .await;
    assert_eq!(s, StatusCode::NOT_FOUND);
}

#[tokio::test]
async fn vote_rate_limit_is_200_per_day() {
    let app = TestApp::seeded().await;
    let now = "2026-12-21T00:00:00.000Z";
    let recent = sauvbusard_server::domain::time::now();
    let mut tx = app.state.pool.begin().await.unwrap();
    for i in 0..200u32 {
        let oid = uid(50000 + i);
        sqlx::query("INSERT INTO observations (id, author_id, seq, observed_at, lat, lon, created_at, updated_at) VALUES (?1, ?2, 1, ?3, 48.7, 6.2, ?3, ?3)")
            .bind(&oid)
            .bind(ALICE)
            .bind(now)
            .execute(&mut *tx)
            .await
            .unwrap();
        sqlx::query("INSERT INTO votes (observation_id, voter_id, value, created_at, updated_at) VALUES (?1, ?2, 1, ?3, ?3)")
            .bind(&oid)
            .bind(BOB)
            .bind(&recent)
            .execute(&mut *tx)
            .await
            .unwrap();
    }
    tx.commit().await.unwrap();
    let (s, _) = app
        .put(
            &format!("/observations/{OBS_PLAIN}/vote"),
            BOB,
            json!({"value": 1}),
        )
        .await;
    assert_eq!(s, StatusCode::TOO_MANY_REQUESTS);
}

#[tokio::test]
async fn endorsements_and_reputation() {
    let app = TestApp::seeded().await;
    let (s, v) = app.get(&format!("/users/{ALICE}"), BOB).await;
    assert_eq!(s, StatusCode::OK);
    assert_eq!(v["pseudonym"], "alice_test");
    assert_eq!(v["member_since"], "2026-01");
    assert_eq!(v["observation_count"], 3);
    assert_eq!(v["nest_count"], 1);
    assert_eq!(v["votes_up_received"], 1);
    assert_eq!(v["endorsement_count"], 1);
    assert_eq!(v["endorsed_by_me"], true);
    assert_eq!(v["reputation_level"], "new");
    assert!(v.get("email").is_none());

    let (s, v) = app
        .put(&format!("/users/{BOB}/endorsement"), BOB, json!({}))
        .await;
    assert_eq!(
        (s, v["code"].as_str()),
        (StatusCode::FORBIDDEN, Some("self_endorsement"))
    );
    let (s, v) = app
        .put(&format!("/users/{ALICE}/endorsement"), COORD, json!({}))
        .await;
    assert_eq!(s, StatusCode::OK);
    assert_eq!(v["endorsed_by_me"], true);
    assert_eq!(v["endorsement_count"], 1);
    let (_, v) = app
        .put(&format!("/users/{ALICE}/endorsement"), COORD, json!({}))
        .await;
    assert_eq!(v["endorsed_by_me"], true);

    let t = app.token(BOB);
    let (s, _, v) = app
        .send(
            Method::DELETE,
            &format!("/api/v1/users/{ALICE}/endorsement"),
            Some(&t),
            None,
        )
        .await;
    assert_eq!(s, StatusCode::OK);
    assert_eq!(v["endorsed_by_me"], false);
    let (s, _) = app.get(&format!("/users/{}", uid(4242)), BOB).await;
    assert_eq!(s, StatusCode::NOT_FOUND);
}

#[tokio::test]
async fn endorsement_limit_is_20_per_day() {
    let app = TestApp::seeded().await;
    let now = sauvbusard_server::domain::time::now();
    for i in 0..19u32 {
        let id = uid(60000 + i);
        sqlx::query("INSERT INTO users (id, email, pseudonym, password_hash, created_at, updated_at, last_seen_at) VALUES (?1, ?2, ?3, 'x', ?4, ?4, ?4)")
            .bind(&id)
            .bind(format!("u{i}@example.test"))
            .bind(format!("user_{i:03}"))
            .bind(&now)
            .execute(&app.state.pool)
            .await
            .unwrap();
        let (s, _) = app
            .put(&format!("/users/{id}/endorsement"), BOB, json!({}))
            .await;
        assert_eq!(s, StatusCode::OK);
    }
    let (s, _) = app
        .put(&format!("/users/{ADMIN}/endorsement"), BOB, json!({}))
        .await;
    assert_eq!(s, StatusCode::TOO_MANY_REQUESTS);
}
