mod common;

use axum::http::{Method, StatusCode};
use common::*;
use serde_json::{Value, json};

async fn app() -> TestApp {
    let app = TestApp::seeded().await;
    app.insert_photo(PHOTO_BOB, Some(OBS_BOB), None, BOB).await;
    app.insert_photo(PHOTO_ALICE, Some(OBS_PLAIN), None, ALICE)
        .await;
    sqlx::query("UPDATE observations SET notes = 'note de test' WHERE author_id IN (?, ?)")
        .bind(ALICE)
        .bind(BOB)
        .execute(&app.state.pool)
        .await
        .unwrap();
    app
}

async fn block(app: &TestApp, user: &str, target: &str) -> (StatusCode, Value) {
    app.put(&format!("/me/blocks/{target}"), user, json!({}))
        .await
}

fn find<'a>(list: &'a Value, id: &str) -> &'a Value {
    list["items"]
        .as_array()
        .unwrap()
        .iter()
        .find(|o| o["id"] == id)
        .unwrap_or_else(|| panic!("{id} missing"))
}

#[tokio::test]
async fn blocking_is_idempotent_listed_and_removes_my_endorsement() {
    let app = app().await;
    let (s, _) = app
        .put(&format!("/users/{BOB}/endorsement"), ALICE, json!({}))
        .await;
    assert_eq!(s, StatusCode::OK);
    assert_eq!(
        app.count(&format!(
            "SELECT COUNT(*) FROM endorsements WHERE endorser_id = '{ALICE}' AND user_id = '{BOB}'"
        ))
        .await,
        1
    );
    let (s, v) = block(&app, ALICE, BOB).await;
    assert_eq!(s, StatusCode::OK);
    assert_eq!(v["user_id"], BOB);
    assert_eq!(v["pseudonym"], "bob_test");
    let created = v["created_at"].clone();
    app.state.clock.advance(chrono::Duration::seconds(10));
    let (s, again) = block(&app, ALICE, BOB).await;
    assert_eq!((s, &again["created_at"]), (StatusCode::OK, &created));
    assert_eq!(app.count("SELECT COUNT(*) FROM user_blocks").await, 1);
    assert_eq!(
        app.count(&format!(
            "SELECT COUNT(*) FROM endorsements WHERE endorser_id = '{ALICE}' AND user_id = '{BOB}'"
        ))
        .await,
        0
    );

    let t = app.token(ALICE);
    let (s, _, list) = app.bearer(Method::GET, "/me/blocks", &t, None).await;
    assert_eq!(s, StatusCode::OK);
    assert_eq!(list.as_array().unwrap().len(), 1);
    assert_eq!(list[0]["pseudonym"], "bob_test");
    let (_, others) = app.get("/me/blocks", BOB).await;
    assert_eq!(others.as_array().unwrap().len(), 0);

    assert_eq!(
        app.delete(&format!("/me/blocks/{BOB}"), ALICE).await,
        StatusCode::NO_CONTENT
    );
    assert_eq!(
        app.delete(&format!("/me/blocks/{BOB}"), ALICE).await,
        StatusCode::NO_CONTENT
    );
    assert_eq!(app.count("SELECT COUNT(*) FROM user_blocks").await, 0);
}

#[tokio::test]
async fn blocking_yourself_or_an_unknown_user_is_refused() {
    let app = app().await;
    let (s, v) = block(&app, ALICE, ALICE).await;
    assert_eq!(
        (s, v["code"].as_str()),
        (StatusCode::UNPROCESSABLE_ENTITY, Some("validation"))
    );
    let (s, _) = block(&app, ALICE, &uid(99999)).await;
    assert_eq!(s, StatusCode::NOT_FOUND);
    let (s, _) = block(&app, ALICE, "not-a-uuid").await;
    assert_eq!(s, StatusCode::NOT_FOUND);
}

#[tokio::test]
async fn at_most_500_users_can_be_hidden() {
    let app = app().await;
    let mut tx = app.state.pool.begin().await.unwrap();
    for n in 0..500 {
        sqlx::query("INSERT INTO users (id, pseudonym, password_hash, status, created_at, updated_at, last_seen_at) VALUES (?1, ?2, 'x', 'active', '2026-01-01T00:00:00.000Z', '2026-01-01T00:00:00.000Z', '2026-01-01T00:00:00.000Z')")
            .bind(uid(50000 + n))
            .bind(format!("masque_{n}"))
            .execute(&mut *tx)
            .await
            .unwrap();
        sqlx::query("INSERT INTO user_blocks (blocker_id, blocked_id, created_at) VALUES (?, ?, '2026-01-01T00:00:00.000Z')")
            .bind(ALICE)
            .bind(uid(50000 + n))
            .execute(&mut *tx)
            .await
            .unwrap();
    }
    tx.commit().await.unwrap();
    let (s, v) = block(&app, ALICE, BOB).await;
    assert_eq!(
        (s, v["code"].as_str()),
        (StatusCode::UNPROCESSABLE_ENTITY, Some("validation"))
    );
    let (s, _) = block(&app, ALICE, &uid(50000)).await;
    assert_eq!(s, StatusCode::OK);
    let (s, _) = block(&app, COORD, BOB).await;
    assert_eq!(s, StatusCode::OK);
}

#[tokio::test]
async fn observations_keep_their_marker_and_tracking_data_but_lose_author_notes_and_media() {
    let app = app().await;
    let path = format!("/observations/{OBS_BOB}");
    let (_, before) = app.get(&path, ALICE).await;
    assert_eq!(before["author_id"], BOB);
    assert_eq!(before["photos"].as_array().unwrap().len(), 1);
    assert_eq!(before["notes"], "note de test");

    assert_eq!(block(&app, ALICE, BOB).await.0, StatusCode::OK);
    let (_, detail) = app.get(&path, ALICE).await;
    let (_, list) = app.get("/observations", ALICE).await;
    for o in [&detail, find(&list, OBS_BOB)] {
        assert_eq!(o["author_hidden"], true);
        assert_eq!(o["author_id"], Value::Null);
        assert_eq!(o["author_pseudonym"], Value::Null);
        assert_eq!(o["notes"], "");
        assert_eq!(o["photos"].as_array().unwrap().len(), 0);
        for k in [
            "lat",
            "lon",
            "species",
            "observed_at",
            "breeding_index",
            "count",
            "sex",
        ] {
            assert_eq!(o[k], before[k], "{k}");
        }
    }
    assert!(find(&list, OBS_PLAIN)["author_hidden"] == false);
    assert_eq!(find(&list, OBS_PLAIN)["notes"], "note de test");
    let (_, coord) = app.get(&path, COORD).await;
    assert_eq!(coord["author_hidden"], false);
    assert_eq!(coord["author_id"], BOB);
    assert_eq!(coord["photos"].as_array().unwrap().len(), 1);

    assert_eq!(
        app.delete(&format!("/me/blocks/{BOB}"), ALICE).await,
        StatusCode::NO_CONTENT
    );
    let (_, after) = app.get(&path, ALICE).await;
    assert_eq!(after, before);
}

#[tokio::test]
async fn the_blocked_user_sees_no_difference() {
    let app = app().await;
    let path = format!("/observations/{OBS_PLAIN}");
    let (_, before) = app.get(&path, BOB).await;
    let (_, profile) = app.get(&format!("/users/{ALICE}"), BOB).await;
    assert_eq!(block(&app, ALICE, BOB).await.0, StatusCode::OK);
    let (_, after) = app.get(&path, BOB).await;
    assert_eq!(after, before);
    let (_, profile_after) = app.get(&format!("/users/{ALICE}"), BOB).await;
    assert_eq!(profile_after, profile);
    assert_eq!(profile_after["blocked_by_me"], false);
    assert_eq!(
        app.count("SELECT COUNT(*) FROM account_events WHERE kind <> 'registered'")
            .await,
        0
    );
    let (s, _) = app
        .post(
            "/observations",
            BOB,
            obs(&uid(9100), "2026-06-01T10:00:00Z"),
        )
        .await;
    assert_eq!(s, StatusCode::CREATED);
    let (s, _) = app.report_from(BOB, 1, "observation", OBS_PLAIN).await;
    assert_eq!(s, StatusCode::CREATED);
}

#[tokio::test]
async fn media_of_a_hidden_user_is_gone_even_on_the_blockers_own_content() {
    let app = app().await;
    app.insert_photo(&uid(613), Some(OBS_PLAIN), None, BOB)
        .await;
    let path = format!("/observations/{OBS_PLAIN}");
    let (_, before) = app.get(&path, ALICE).await;
    assert_eq!(before["photos"].as_array().unwrap().len(), 2);
    assert_eq!(block(&app, ALICE, BOB).await.0, StatusCode::OK);
    let (_, after) = app.get(&path, ALICE).await;
    let ids: Vec<&str> = after["photos"]
        .as_array()
        .unwrap()
        .iter()
        .map(|p| p["id"].as_str().unwrap())
        .collect();
    assert_eq!(ids, [PHOTO_ALICE]);
    let t = app.token(ALICE);
    assert_eq!(app.photo_status(&uid(613), &t).await, StatusCode::NOT_FOUND);
    assert_eq!(app.photo_status(PHOTO_BOB, &t).await, StatusCode::NOT_FOUND);
    assert_eq!(app.photo_status(PHOTO_ALICE, &t).await, StatusCode::OK);
    assert_eq!(
        app.photo_status(PHOTO_BOB, &app.token(COORD)).await,
        StatusCode::OK
    );
    assert_eq!(
        app.photo_status(&uid(613), &app.token(BOB)).await,
        StatusCode::OK
    );
}

#[tokio::test]
async fn nests_never_disappear_but_the_author_and_media_do() {
    let app = app().await;
    let nest_id = uid(9200);
    let (s, v) = app
        .post("/nests", BOB, nest(&nest_id, "2026-06-01T10:00:00Z"))
        .await;
    assert_eq!(s, StatusCode::CREATED, "{v}");
    sqlx::query("UPDATE nests SET remarks = 'remarque de test' WHERE id = ?")
        .bind(&nest_id)
        .execute(&app.state.pool)
        .await
        .unwrap();
    app.insert_photo(&uid(614), None, Some(&nest_id), BOB).await;
    let path = format!("/nests/{nest_id}");
    let (_, before) = app.get(&path, ADMIN).await;
    assert_eq!(before["photos"].as_array().unwrap().len(), 1);

    assert_eq!(block(&app, ADMIN, BOB).await.0, StatusCode::OK);
    let (_, detail) = app.get(&path, ADMIN).await;
    let (_, list) = app.get("/nests", ADMIN).await;
    for n in [&detail, find(&list, &nest_id)] {
        assert_eq!(n["author_hidden"], true);
        assert_eq!(n["author_id"], Value::Null);
        assert_eq!(n["author_pseudonym"], Value::Null);
        assert_eq!(n["status"], "suspected");
        assert_eq!(n["lat"], before["lat"]);
        assert_eq!(n["species"], before["species"]);
    }
    assert_eq!(detail["remarks"], "remarque de test");
    assert_eq!(detail["photos"].as_array().unwrap().len(), 0);
    assert!(detail["status_history"].is_array());
    let (_, other) = app.get(&path, COORD).await;
    assert_eq!(other["author_hidden"], false);
    assert_eq!(other["photos"].as_array().unwrap().len(), 1);
}

#[tokio::test]
async fn votes_of_a_hidden_user_still_count() {
    let app = app().await;
    sqlx::query("UPDATE users SET created_at = '2026-01-01T00:00:00.000Z' WHERE id = ?")
        .bind(BOB)
        .execute(&app.state.pool)
        .await
        .unwrap();
    let (s, v) = app
        .put(
            &format!("/observations/{OBS_PLAIN}/vote"),
            BOB,
            json!({"value": 1}),
        )
        .await;
    assert_eq!((s, &v["counted"]), (StatusCode::OK, &json!(true)));
    assert_eq!(block(&app, ALICE, BOB).await.0, StatusCode::OK);
    for viewer in [ALICE, COORD] {
        let (_, o) = app.get(&format!("/observations/{OBS_PLAIN}"), viewer).await;
        assert_eq!(o["votes_up"], 1, "{viewer}");
    }
    let (s, _) = app
        .put(
            &format!("/observations/{OBS_SENSITIVE}/vote"),
            BOB,
            json!({"value": 1}),
        )
        .await;
    assert_eq!(s, StatusCode::OK);
}

#[tokio::test]
async fn a_hidden_profile_shows_only_the_hidden_placeholder() {
    let app = app().await;
    let (_, plain) = app.get(&format!("/users/{BOB}"), ALICE).await;
    assert_eq!(plain["blocked_by_me"], false);
    assert_eq!(plain["pseudonym"], "bob_test");
    assert_eq!(plain["observation_count"], 3);
    assert_eq!(block(&app, ALICE, BOB).await.0, StatusCode::OK);
    let (s, v) = app.get(&format!("/users/{BOB}"), ALICE).await;
    assert_eq!(s, StatusCode::OK);
    assert_eq!(v["blocked_by_me"], true);
    assert_eq!(v["pseudonym"], "Utilisateur masqué");
    assert_eq!(v["display_name"], Value::Null);
    assert_eq!(v["observation_count"], 0);
    assert_eq!(v["endorsement_count"], 0);
    let (_, other) = app.get(&format!("/users/{BOB}"), COORD).await;
    assert_eq!(other["blocked_by_me"], false);
    assert_eq!(other["pseudonym"], "bob_test");
}

#[tokio::test]
async fn a_hidden_users_media_cannot_be_reported_by_the_blocker_but_their_content_can() {
    let app = app().await;
    assert_eq!(block(&app, ALICE, BOB).await.0, StatusCode::OK);
    let (s, _) = app.report_from(ALICE, 1, "photo", PHOTO_BOB).await;
    assert_eq!(s, StatusCode::NOT_FOUND);
    let (s, _) = app.report_from(ALICE, 2, "observation", OBS_BOB).await;
    assert_eq!(s, StatusCode::CREATED);
    let (s, _) = app.report_from(ALICE, 3, "user", BOB).await;
    assert_eq!(s, StatusCode::CREATED);
}

#[tokio::test]
async fn deleting_the_blocked_account_drops_the_block() {
    let app = app().await;
    assert_eq!(block(&app, ALICE, BOB).await.0, StatusCode::OK);
    sauvbusard_server::auth::accounts::erase_user(
        &app.state.pool,
        app.state.photos.as_ref(),
        BOB,
        "anonymise",
    )
    .await
    .unwrap();
    assert_eq!(app.count("SELECT COUNT(*) FROM user_blocks").await, 0);
    let (_, list) = app.get("/me/blocks", ALICE).await;
    assert_eq!(list.as_array().unwrap().len(), 0);
}
