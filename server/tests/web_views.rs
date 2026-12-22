mod common;

use axum::http::{Method, StatusCode};
use common::*;
use serde_json::{Value, json};

fn view(kind: &str, name: &str, state: &str) -> Value {
    json!({"kind": kind, "name": name, "state": state, "pinned": false})
}

#[tokio::test]
async fn views_are_created_listed_updated_and_deleted_by_their_owner() {
    let app = TestApp::seeded().await;
    let (a, b) = (uid(9001), uid(9002));
    let (s, v) = app
        .put(
            &format!("/me/views/{a}"),
            ALICE,
            view("observations", "Pygargus 2026", "species=pygargus"),
        )
        .await;
    assert_eq!(s, StatusCode::OK, "{v}");
    assert_eq!(
        (v["id"].as_str(), v["kind"].as_str(), v["pinned"].clone()),
        (Some(a.as_str()), Some("observations"), json!(false))
    );
    assert_eq!(v["created_at"], v["updated_at"]);
    app.state.clock.advance(chrono::Duration::seconds(5));
    let mut changed = view("nests", " Nids suivis ", "status=marked");
    changed["pinned"] = json!(true);
    let (s, v2) = app.put(&format!("/me/views/{a}"), ALICE, changed).await;
    assert_eq!(s, StatusCode::OK);
    assert_eq!(
        (
            v2["kind"].as_str(),
            v2["name"].as_str(),
            v2["pinned"].clone()
        ),
        (Some("nests"), Some("Nids suivis"), json!(true))
    );
    assert_eq!(v2["created_at"], v["created_at"]);
    assert!(v2["updated_at"].as_str() > v["updated_at"].as_str());
    app.put(
        &format!("/me/views/{b}"),
        ALICE,
        view("map", "Carte", "bbox=1,2,3,4"),
    )
    .await;
    app.put(
        &format!("/me/views/{}", uid(9003)),
        BOB,
        view("map", "Autre", "x"),
    )
    .await;

    let (_, all) = app.get("/me/views", ALICE).await;
    assert_eq!(all.as_array().unwrap().len(), 2);
    assert_eq!(all[0]["id"], b);
    let (_, maps) = app.get("/me/views?kind=map", ALICE).await;
    assert_eq!(maps.as_array().unwrap().len(), 1);
    assert_eq!(
        app.get("/me/views?kind=nope", ALICE).await.0,
        StatusCode::UNPROCESSABLE_ENTITY
    );
    assert_eq!(
        app.get("/me/views?kind=map,nests", ALICE).await.0,
        StatusCode::UNPROCESSABLE_ENTITY
    );
    assert_eq!(
        app.get("/me/views", BOB).await.1.as_array().unwrap().len(),
        1
    );

    assert_eq!(
        app.delete(&format!("/me/views/{a}"), ALICE).await,
        StatusCode::NO_CONTENT
    );
    assert_eq!(
        app.delete(&format!("/me/views/{a}"), ALICE).await,
        StatusCode::NO_CONTENT
    );
    assert_eq!(
        app.get("/me/views", ALICE)
            .await
            .1
            .as_array()
            .unwrap()
            .len(),
        1
    );
}

#[tokio::test]
async fn nobody_reads_changes_or_deletes_the_views_of_someone_else() {
    let app = TestApp::seeded().await;
    let id = uid(9010);
    app.put(
        &format!("/me/views/{id}"),
        ALICE,
        view("map", "Privée", "secret=1"),
    )
    .await;
    let (s, v) = app
        .put(&format!("/me/views/{id}"), BOB, view("map", "Prise", "x"))
        .await;
    assert_eq!(
        (s, v["code"].as_str()),
        (StatusCode::NOT_FOUND, Some("not_found"))
    );
    assert_eq!(
        app.delete(&format!("/me/views/{id}"), BOB).await,
        StatusCode::NO_CONTENT
    );
    let (_, mine) = app.get("/me/views", ALICE).await;
    assert_eq!(
        (mine[0]["name"].as_str(), mine[0]["state"].as_str()),
        (Some("Privée"), Some("secret=1"))
    );
    assert!(
        !app.get("/me/views", BOB)
            .await
            .1
            .to_string()
            .contains("Privée")
    );
    let t = app.token(ALICE);
    for (m, p) in [
        (Method::GET, "/api/v1/me/views"),
        (Method::PUT, &format!("/api/v1/me/views/{id}")),
        (Method::DELETE, &format!("/api/v1/me/views/{id}")),
    ] {
        assert_eq!(
            app.send(m, p, None, Some(view("map", "x", "y"))).await.0,
            StatusCode::UNAUTHORIZED,
            "{p}"
        );
    }
    let _ = t;
}

#[tokio::test]
async fn validation_of_kind_name_state_and_pinned() {
    let app = TestApp::seeded().await;
    let id = uid(9020);
    let put = |body: Value| {
        let app = &app;
        let path = format!("/me/views/{id}");
        async move { app.put(&path, ALICE, body).await }
    };
    for kind in [
        "map",
        "observations",
        "nests",
        "media",
        "analysis",
        "sql",
        "admin_users",
        "admin_trash",
        "admin_events",
    ] {
        assert_eq!(put(view(kind, "ok", "s")).await.0, StatusCode::OK, "{kind}");
    }
    for body in [
        view("planet", "n", "s"),
        view("map", "", "s"),
        view("map", "   ", "s"),
        view("map", &"x".repeat(81), "s"),
        view("map", "n", &"x".repeat(4097)),
        json!({"kind": "map", "name": "n"}),
        json!({"kind": "map", "name": "n", "state": "s", "pinned": "yes"}),
        json!({"name": "n", "state": "s"}),
    ] {
        let (s, v) = put(body.clone()).await;
        assert_eq!(
            (s, v["code"].as_str()),
            (StatusCode::UNPROCESSABLE_ENTITY, Some("validation")),
            "{body}"
        );
    }
    assert_eq!(
        put(view("map", &"x".repeat(80), &"s".repeat(4096))).await.0,
        StatusCode::OK
    );
    assert_eq!(
        put(view("sql", "n", &"s".repeat(20_000))).await.0,
        StatusCode::OK
    );
    assert_eq!(
        put(view("sql", "n", &"s".repeat(20_001))).await.0,
        StatusCode::UNPROCESSABLE_ENTITY
    );
    assert_eq!(
        app.put("/me/views/not-a-uuid", ALICE, view("map", "n", "s"))
            .await
            .0,
        StatusCode::UNPROCESSABLE_ENTITY
    );
}

#[tokio::test]
async fn an_account_holds_at_most_two_hundred_views() {
    let app = TestApp::seeded().await;
    for i in 0..200 {
        let (s, v) = app
            .put(
                &format!("/me/views/{}", uid(10_000 + i)),
                ALICE,
                view("map", "v", "s"),
            )
            .await;
        assert_eq!(s, StatusCode::OK, "{i}: {v}");
    }
    let (s, v) = app
        .put(
            &format!("/me/views/{}", uid(10_200)),
            ALICE,
            view("map", "v", "s"),
        )
        .await;
    assert_eq!(
        (s, v["code"].as_str()),
        (StatusCode::UNPROCESSABLE_ENTITY, Some("validation"))
    );
    assert_eq!(
        app.put(
            &format!("/me/views/{}", uid(10_000)),
            ALICE,
            view("map", "renamed", "s")
        )
        .await
        .0,
        StatusCode::OK
    );
    assert_eq!(
        app.put(
            &format!("/me/views/{}", uid(10_200)),
            BOB,
            view("map", "v", "s")
        )
        .await
        .0,
        StatusCode::OK
    );
    assert_eq!(
        app.delete(&format!("/me/views/{}", uid(10_001)), ALICE)
            .await,
        StatusCode::NO_CONTENT
    );
    assert_eq!(
        app.put(
            &format!("/me/views/{}", uid(10_201)),
            ALICE,
            view("map", "v", "s")
        )
        .await
        .0,
        StatusCode::OK
    );
}

#[tokio::test]
async fn views_are_exported_and_erased_with_the_account() {
    let app = TestApp::seeded().await;
    let id = uid(9030);
    app.put(
        &format!("/me/views/{id}"),
        BOB,
        view("analysis", "Mon analyse", "sql=1"),
    )
    .await;
    let (_, export) = app.get("/me/export", BOB).await;
    assert_eq!(export["saved_views"].as_array().unwrap().len(), 1);
    assert_eq!(export["saved_views"][0]["name"], "Mon analyse");
    let (_, other) = app.get("/me/export", ALICE).await;
    assert_eq!(other["saved_views"], json!([]));

    let (s, _, _) = app
        .bearer(
            Method::DELETE,
            "/me",
            &app.token(BOB),
            Some(json!({"password": PASSWORD, "observations": "delete"})),
        )
        .await;
    assert!(s.is_success(), "{s}");
    let (s, _, _) = app
        .bearer(
            Method::POST,
            "/me/deletion/confirm",
            &app.token(BOB),
            Some(json!({"password": PASSWORD})),
        )
        .await;
    assert_eq!(s, StatusCode::NO_CONTENT);
    assert_eq!(app.count("SELECT COUNT(*) FROM saved_views WHERE user_id = '01900000-0000-7000-8000-000000000004'").await, 0);
}
