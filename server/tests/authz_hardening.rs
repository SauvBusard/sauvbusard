mod common;

use axum::http::{Method, StatusCode};
use common::*;
use serde_json::{Value, json};

fn soon() -> String {
    (chrono::Utc::now() + chrono::Duration::minutes(2))
        .to_rfc3339_opts(chrono::SecondsFormat::Millis, true)
}

async fn deleted_at(app: &TestApp, table: &str, id: &str) -> Option<String> {
    sqlx::query_scalar(sqlx::AssertSqlSafe(format!(
        "SELECT deleted_at FROM {table} WHERE id = ?"
    )))
    .bind(id)
    .fetch_one(&app.state.pool)
    .await
    .expect("row")
}

#[tokio::test]
async fn moderated_trash_cannot_be_undone_by_an_update() {
    let app = TestApp::seeded().await;
    app.report_from(ALICE, 1, "observation", OBS_BOB).await;
    let (s, _) = app.resolve("observation", OBS_BOB, "trash").await;
    assert_eq!(s, StatusCode::OK);
    let body = obs(OBS_BOB, &soon());
    let (s, v) = app
        .put(&format!("/observations/{OBS_BOB}"), BOB, body.clone())
        .await;
    assert!(s.is_success(), "{s} {v}");
    assert!(deleted_at(&app, "observations", OBS_BOB).await.is_some());
    let t = app.token(BOB);
    let (s, _, v) = app
        .bearer(
            Method::POST,
            "/sync/push",
            &t,
            Some(json!({"observations": [obs(OBS_BOB, &(chrono::Utc::now() + chrono::Duration::minutes(3)).to_rfc3339_opts(chrono::SecondsFormat::Millis, true))]})),
        )
        .await;
    assert!(s.is_success(), "{s} {v}");
    assert!(deleted_at(&app, "observations", OBS_BOB).await.is_some());
    assert_eq!(
        app.get(&format!("/observations/{OBS_BOB}"), ALICE).await.0,
        StatusCode::NOT_FOUND
    );
}

#[tokio::test]
async fn moderated_nest_and_its_children_stay_trashed_after_an_update() {
    let app = TestApp::seeded().await;
    app.report_from(BOB, 1, "nest", NEST).await;
    let (s, v) = app.resolve("nest", NEST, "trash").await;
    assert_eq!(s, StatusCode::OK, "{v}");
    let mut body = nest(NEST, &soon());
    body["status"] = json!("located");
    let (s, v) = app.put(&format!("/nests/{NEST}"), ALICE, body).await;
    assert!(s.is_success(), "{s} {v}");
    assert!(deleted_at(&app, "nests", NEST).await.is_some());
    let visit = uid(7300);
    let (s, v) = app
        .post(
            &format!("/nests/{NEST}/visits"),
            ALICE,
            json!({"id": visit, "nest_id": NEST, "visited_at": "2026-06-01T10:00:00Z",
                   "created_at": "2026-06-01T10:00:00Z", "updated_at": "2026-06-01T10:00:00Z"}),
        )
        .await;
    assert!(s.is_success() || s == StatusCode::NOT_FOUND, "{s} {v}");
    if s.is_success() {
        assert!(deleted_at(&app, "nest_visits", &visit).await.is_some());
    }
}

#[tokio::test]
async fn coordinator_cannot_move_a_nest_out_of_their_sector() {
    let app = TestApp::seeded().await;
    let mut body = nest(NEST, "2026-12-01T10:00:00Z");
    body["status"] = json!("located");
    body["lat"] = json!(48.17234);
    body["lon"] = json!(6.45123);
    let (s, v) = app
        .put(&format!("/nests/{NEST}"), COORD, body.clone())
        .await;
    assert_eq!(s, StatusCode::FORBIDDEN, "{v}");
    body["lat"] = json!(48.69);
    body["lon"] = json!(6.18);
    let (s, v) = app
        .put(&format!("/nests/{NEST}"), COORD, body.clone())
        .await;
    assert_eq!(s, StatusCode::OK, "{v}");
    body["updated_at"] = json!("2026-12-02T10:00:00Z");
    body["lat"] = json!(48.17234);
    body["lon"] = json!(6.45123);
    let (s, v) = app.put(&format!("/nests/{NEST}"), ALICE, body).await;
    assert_eq!(s, StatusCode::OK, "{v}");
}

#[tokio::test]
async fn public_profile_hides_accounts_that_are_not_active() {
    let app = TestApp::seeded().await;
    let (s, v) = app.register("pending_bird").await;
    assert_eq!(s, StatusCode::CREATED, "{v}");
    let id = v["user"]["id"].as_str().unwrap().to_string();
    assert_eq!(
        app.get(&format!("/users/{id}"), BOB).await.0,
        StatusCode::NOT_FOUND
    );
    assert_eq!(
        app.put(&format!("/users/{id}/endorsement"), BOB, json!({}))
            .await
            .0,
        StatusCode::NOT_FOUND
    );
    assert_eq!(
        app.get(&format!("/users/{id}"), ADMIN).await.0,
        StatusCode::OK
    );
}

#[tokio::test]
async fn admin_without_a_2fa_session_sees_positions_but_no_farmer_contact() {
    let app = TestApp::seeded().await;
    let t = app.token_without_mfa(ADMIN);
    let (s, _, v) = app
        .bearer(Method::GET, &format!("/nests/{NEST}"), &t, None)
        .await;
    assert_eq!(s, StatusCode::OK);
    assert_eq!(v["location_precision"], "exact");
    assert_eq!(v["lat"], 48.69012);
    assert_eq!(v["lieu_dit"], "Lieu-dit fictif");
    assert_eq!(v["farmer_contact"], Value::Null);
    let (_, v) = app.get(&format!("/nests/{NEST}"), ADMIN).await;
    assert_eq!(
        v["farmer_contact"],
        "agriculteur-fictif@example.test 00 00 00 00 00"
    );
}

#[tokio::test]
async fn an_access_token_dies_with_its_session() {
    let app = TestApp::seeded().await;
    let (s, _, login) = app.login("bob_test", PASSWORD).await;
    assert_eq!(s, StatusCode::OK, "{login}");
    let access = login["access_token"].as_str().unwrap().to_string();
    assert_eq!(
        app.bearer(Method::GET, "/me", &access, None).await.0,
        StatusCode::OK
    );
    let (s, _, v) = app
        .bearer(
            Method::POST,
            "/me/password",
            &access,
            Some(json!({"current_password": PASSWORD, "new_password": "another-password-2"})),
        )
        .await;
    assert!(s.is_success(), "{s} {v}");
    assert_eq!(
        app.bearer(Method::GET, "/me", &access, None).await.0,
        StatusCode::UNAUTHORIZED
    );
}

#[tokio::test]
async fn repeated_login_failures_lock_the_account_not_the_others() {
    let app = TestApp::with_args(&["--auth-rate-limit-per-min", "1000"]).await;
    app.seed().await;
    for _ in 0..20 {
        let (s, _, _) = app.login("bob_test", "wrong-password-0").await;
        assert_eq!(s, StatusCode::UNAUTHORIZED);
    }
    let (s, h, _) = app.login("bob_test", PASSWORD).await;
    assert_eq!(s, StatusCode::TOO_MANY_REQUESTS);
    assert!(h.contains_key("retry-after"));
    let (s, _, _) = app.login("Bob_Test", "wrong-password-0").await;
    assert_eq!(s, StatusCode::TOO_MANY_REQUESTS);
    let (s, _, _) = app.login("alice_test", PASSWORD).await;
    assert_eq!(s, StatusCode::OK);
}

#[tokio::test]
async fn current_password_checks_are_throttled() {
    let app = TestApp::with_args(&["--auth-rate-limit-per-min", "10"]).await;
    app.seed().await;
    let mut last = StatusCode::OK;
    for _ in 0..12 {
        let (s, _) = app
            .post(
                "/me/password",
                BOB,
                json!({"current_password": "not-the-password", "new_password": "another-password-2"}),
            )
            .await;
        last = s;
    }
    assert_eq!(last, StatusCode::TOO_MANY_REQUESTS);
}

#[tokio::test]
async fn concurrent_media_lists_do_not_exhaust_the_pool() {
    let app = TestApp::seeded().await;
    app.insert_photo(PHOTO_BOB, Some(OBS_BOB), None, BOB).await;
    let calls = (0..24).map(|_| app.get("/media", ALICE));
    let all = tokio::time::timeout(
        std::time::Duration::from_secs(20),
        futures_join(calls.collect()),
    )
    .await
    .expect("no pool starvation");
    assert!(all.iter().all(|(s, _)| *s == StatusCode::OK));
}

async fn futures_join<F: std::future::Future>(fs: Vec<F>) -> Vec<F::Output> {
    let mut set = Vec::new();
    for f in fs {
        set.push(Box::pin(f));
    }
    let mut out = Vec::new();
    let mut pending: Vec<_> = set.into_iter().map(Some).collect();
    std::future::poll_fn(|cx| {
        let mut done = true;
        for slot in pending.iter_mut() {
            if let Some(f) = slot {
                match f.as_mut().poll(cx) {
                    std::task::Poll::Ready(v) => {
                        out.push(v);
                        *slot = None;
                    }
                    std::task::Poll::Pending => done = false,
                }
            }
        }
        if done {
            std::task::Poll::Ready(())
        } else {
            std::task::Poll::Pending
        }
    })
    .await;
    out
}
