mod common;

use axum::http::{Method, StatusCode};
use chrono::Duration;
use common::*;
use sauvbusard_server::domain::actor::load_actor;
use sauvbusard_server::moderation::Target;
use sauvbusard_server::moderation::guard::media_visible;
use serde_json::{Value, json};

async fn app() -> TestApp {
    let app = TestApp::seeded().await;
    app.insert_photo(PHOTO_BOB, Some(OBS_BOB), None, BOB).await;
    app.insert_video(VIDEO_BOB, OBS_BOB, BOB, 1000, 100).await;
    app
}

fn body(id: u32, target_type: &str, target_id: &str, reason: &str) -> Value {
    json!({"id": uid(id), "target_type": target_type, "target_id": target_id, "reason": reason})
}

#[tokio::test]
async fn a_report_is_recorded_with_its_target_author_and_is_idempotent() {
    let app = app().await;
    let (s, v) = app
        .post("/reports", ALICE, body(1, "observation", OBS_BOB, "spam"))
        .await;
    assert_eq!(s, StatusCode::CREATED, "{v}");
    assert_eq!(v["id"], uid(1));
    assert_eq!(
        (
            v["status"].as_str(),
            v["comment"].clone(),
            v["resolved_at"].clone()
        ),
        (Some("open"), Value::Null, Value::Null)
    );
    assert_eq!(v["reason"], "spam");
    assert_eq!(v["target_type"], "observation");
    let author: String = sqlx::query_scalar("SELECT target_author_id FROM reports WHERE id = ?")
        .bind(uid(1))
        .fetch_one(&app.state.pool)
        .await
        .unwrap();
    assert_eq!(author, BOB);

    let (s, again) = app
        .post("/reports", ALICE, body(1, "observation", OBS_BOB, "spam"))
        .await;
    assert_eq!((s, &again["id"]), (StatusCode::OK, &json!(uid(1))));
    let (s, other_id) = app
        .post(
            "/reports",
            ALICE,
            body(2, "observation", OBS_BOB, "harassment"),
        )
        .await;
    assert_eq!((s, &other_id["id"]), (StatusCode::OK, &json!(uid(1))));
    assert_eq!(app.count("SELECT COUNT(*) FROM reports").await, 1);

    let (s, _) = app
        .post("/reports", COORD, body(3, "observation", OBS_BOB, "spam"))
        .await;
    assert_eq!(s, StatusCode::CREATED);
    assert_eq!(app.count("SELECT COUNT(*) FROM reports").await, 2);
    let (s, _) = app
        .post("/reports", BOB, body(1, "observation", OBS_PLAIN, "spam"))
        .await;
    assert_eq!(s, StatusCode::UNPROCESSABLE_ENTITY);
}

#[tokio::test]
async fn every_target_type_can_be_reported_with_its_author_frozen() {
    let app = app().await;
    let cases = [
        ("observation", OBS_BOB.to_string(), BOB),
        ("nest", NEST.to_string(), ALICE),
        ("photo", PHOTO_BOB.to_string(), BOB),
        ("video", VIDEO_BOB.to_string(), BOB),
        ("user", BOB.to_string(), BOB),
    ];
    let reporter = if true { COORD } else { ADMIN };
    for (i, (kind, id, author)) in cases.iter().enumerate() {
        let (s, v) = app
            .post(
                "/reports",
                reporter,
                body(10 + i as u32, kind, id, "inappropriate"),
            )
            .await;
        assert_eq!(s, StatusCode::CREATED, "{kind}: {v}");
        let frozen: String =
            sqlx::query_scalar("SELECT target_author_id FROM reports WHERE id = ?")
                .bind(uid(10 + i as u32))
                .fetch_one(&app.state.pool)
                .await
                .unwrap();
        assert_eq!(&frozen, author, "{kind}");
    }
}

#[tokio::test]
async fn invalid_reports_are_rejected() {
    let app = app().await;
    let fields = |v: &Value| -> Vec<String> {
        v["errors"]
            .as_array()
            .map(|a| {
                a.iter()
                    .map(|e| e["field"].as_str().unwrap().to_string())
                    .collect()
            })
            .unwrap_or_default()
    };
    let (s, v) = app
        .post(
            "/reports",
            ALICE,
            body(1, "observation", OBS_BOB, "nonsense"),
        )
        .await;
    assert_eq!(
        (s, fields(&v)),
        (StatusCode::UNPROCESSABLE_ENTITY, vec!["reason".to_string()])
    );
    let (s, v) = app
        .post("/reports", ALICE, body(1, "visit", OBS_BOB, "spam"))
        .await;
    assert_eq!(
        (s, fields(&v)),
        (
            StatusCode::UNPROCESSABLE_ENTITY,
            vec!["target_type".to_string()]
        )
    );
    let (s, v) = app
        .post(
            "/reports",
            ALICE,
            body(1, "observation", "not-a-uuid", "spam"),
        )
        .await;
    assert_eq!(
        (s, fields(&v)),
        (
            StatusCode::UNPROCESSABLE_ENTITY,
            vec!["target_id".to_string()]
        )
    );
    let (s, v) = app
        .post("/reports", ALICE, body(1, "observation", OBS_BOB, "other"))
        .await;
    assert_eq!(
        (s, fields(&v)),
        (
            StatusCode::UNPROCESSABLE_ENTITY,
            vec!["comment".to_string()]
        )
    );
    let mut long = body(1, "observation", OBS_BOB, "spam");
    long["comment"] = json!("x".repeat(501));
    let (s, v) = app.post("/reports", ALICE, long).await;
    assert_eq!(
        (s, fields(&v)),
        (
            StatusCode::UNPROCESSABLE_ENTITY,
            vec!["comment".to_string()]
        )
    );
    let mut max = body(1, "observation", OBS_BOB, "other");
    max["comment"] = json!("x".repeat(500));
    let (s, v) = app.post("/reports", ALICE, max).await;
    assert_eq!(s, StatusCode::CREATED, "{v}");
    assert_eq!(v["comment"].as_str().unwrap().len(), 500);
    let mut blank = body(2, "nest", NEST, "other");
    blank["comment"] = json!("   ");
    let (s, _) = app.post("/reports", COORD, blank).await;
    assert_eq!(s, StatusCode::UNPROCESSABLE_ENTITY);
    assert_eq!(app.count("SELECT COUNT(*) FROM reports").await, 1);
}

#[tokio::test]
async fn own_content_and_self_cannot_be_reported() {
    let app = app().await;
    for (n, kind, id) in [
        (1, "observation", OBS_PLAIN.to_string()),
        (2, "nest", NEST.to_string()),
        (3, "user", ALICE.to_string()),
    ] {
        let (s, v) = app
            .post("/reports", ALICE, body(n, kind, &id, "spam"))
            .await;
        assert_eq!(
            (s, v["code"].as_str()),
            (StatusCode::UNPROCESSABLE_ENTITY, Some("validation")),
            "{kind}"
        );
    }
    app.insert_photo(PHOTO_ALICE, Some(OBS_PLAIN), None, ALICE)
        .await;
    let (s, _) = app
        .post("/reports", ALICE, body(4, "photo", PHOTO_ALICE, "spam"))
        .await;
    assert_eq!(s, StatusCode::UNPROCESSABLE_ENTITY);
    assert_eq!(app.count("SELECT COUNT(*) FROM reports").await, 0);
}

#[tokio::test]
async fn unknown_trashed_or_invisible_targets_are_404() {
    let app = app().await;
    for (n, kind, id) in [
        (1, "observation", uid(99999)),
        (2, "photo", uid(99998)),
        (3, "user", uid(99997)),
        (4, "nest", uid(99996)),
        (5, "video", uid(99995)),
    ] {
        let (s, _) = app
            .post("/reports", ALICE, body(n, kind, &id, "spam"))
            .await;
        assert_eq!(s, StatusCode::NOT_FOUND, "{kind}");
    }
    assert_eq!(
        app.delete(&format!("/observations/{OBS_BOB}"), BOB).await,
        StatusCode::NO_CONTENT
    );
    for (n, kind, id) in [
        (6, "observation", OBS_BOB),
        (7, "photo", PHOTO_BOB),
        (8, "video", VIDEO_BOB),
    ] {
        let (s, _) = app.post("/reports", ALICE, body(n, kind, id, "spam")).await;
        assert_eq!(s, StatusCode::NOT_FOUND, "{kind} of a trashed parent");
    }
    sqlx::query("UPDATE users SET deletion_due_at = '2027-01-01T00:00:00.000Z', deletion_requested_at = '2026-12-01T00:00:00.000Z', deletion_mode = 'delete' WHERE id = ?")
        .bind(BOB)
        .execute(&app.state.pool)
        .await
        .unwrap();
    let (s, _) = app
        .post("/reports", ALICE, body(9, "user", BOB, "spam"))
        .await;
    assert_eq!(s, StatusCode::NOT_FOUND);
}

#[tokio::test]
async fn only_active_accounts_report_and_anonymous_calls_are_refused() {
    let app = app().await;
    let (_, v) = app.register("pending_user").await;
    let t = v["access_token"].as_str().unwrap().to_string();
    let (s, _) = app
        .report_as(&t, &uid(1), "observation", OBS_BOB, "spam")
        .await;
    assert_eq!(s, StatusCode::FORBIDDEN);
    let (s, _, _) = app
        .anon(
            Method::POST,
            "/reports",
            Some(body(2, "observation", OBS_BOB, "spam")),
        )
        .await;
    assert_eq!(s, StatusCode::UNAUTHORIZED);
}

#[tokio::test]
async fn twenty_reports_per_day_then_429() {
    let app = app().await;
    let at = app.state.clock.stamp();
    for n in 0..19 {
        sqlx::query("INSERT INTO reports (id, reporter_id, target_type, target_id, target_author_id, reason, status, created_at, resolved_at, resolution) VALUES (?1, ?2, 'observation', ?3, ?4, 'spam', 'dismissed', ?5, ?5, 'dismiss')")
            .bind(uid(20000 + n))
            .bind(ALICE)
            .bind(uid(30000 + n))
            .bind(BOB)
            .bind(&at)
            .execute(&app.state.pool)
            .await
            .unwrap();
    }
    let (s, _) = app
        .post("/reports", ALICE, body(1, "observation", OBS_BOB, "spam"))
        .await;
    assert_eq!(s, StatusCode::CREATED);
    let t = app.token(ALICE);
    let (s, h, v) = app
        .bearer(
            Method::POST,
            "/reports",
            &t,
            Some(body(2, "user", BOB, "spam")),
        )
        .await;
    assert_eq!(
        (s, v["code"].as_str()),
        (StatusCode::TOO_MANY_REQUESTS, Some("rate_limited"))
    );
    assert!(h.contains_key("retry-after"));
    let (s, _) = app
        .post("/reports", ALICE, body(1, "observation", OBS_BOB, "spam"))
        .await;
    assert_eq!(s, StatusCode::OK, "a replay is not counted");
    let (s, _) = app
        .post("/reports", COORD, body(3, "user", BOB, "spam"))
        .await;
    assert_eq!(s, StatusCode::CREATED, "other users keep their own budget");
    app.state.clock.advance(Duration::hours(25));
    let (s, _) = app
        .post("/reports", ALICE, body(2, "user", BOB, "spam"))
        .await;
    assert_eq!(s, StatusCode::CREATED);
}

#[tokio::test]
async fn my_reports_are_listed_newest_first_with_their_state_only() {
    let app = app().await;
    for (n, kind, id) in [
        (1, "observation", OBS_BOB.to_string()),
        (2, "user", BOB.to_string()),
        (3, "nest", NEST.to_string()),
    ] {
        app.state.clock.advance(Duration::seconds(5));
        let (s, _) = app
            .post("/reports", COORD, body(n, kind, &id, "spam"))
            .await;
        assert_eq!(s, StatusCode::CREATED);
    }
    let (s, v) = app.get("/me/reports?limit=2", COORD).await;
    assert_eq!(s, StatusCode::OK);
    let ids: Vec<&str> = v["items"]
        .as_array()
        .unwrap()
        .iter()
        .map(|r| r["id"].as_str().unwrap())
        .collect();
    assert_eq!(ids, [uid(3), uid(2)]);
    let (_, rest) = app
        .get(
            &format!(
                "/me/reports?limit=2&cursor={}",
                v["next_cursor"].as_str().unwrap()
            ),
            COORD,
        )
        .await;
    assert_eq!(rest["items"][0]["id"], uid(1));
    assert_eq!(rest["next_cursor"], Value::Null);
    let (_, other) = app.get("/me/reports", ALICE).await;
    assert_eq!(other["items"].as_array().unwrap().len(), 0);

    let (s, _) = app.resolve("user", BOB, "dismiss").await;
    assert_eq!(s, StatusCode::OK);
    let (s, _) = app.resolve("observation", OBS_BOB, "suspend").await;
    assert_eq!(s, StatusCode::OK);
    let (_, v) = app.get("/me/reports", COORD).await;
    let states: Vec<(&str, &str)> = v["items"]
        .as_array()
        .unwrap()
        .iter()
        .map(|r| {
            (
                r["target_type"].as_str().unwrap(),
                r["status"].as_str().unwrap(),
            )
        })
        .collect();
    assert_eq!(
        states,
        [
            ("nest", "open"),
            ("user", "dismissed"),
            ("observation", "actioned")
        ]
    );
    let item = &v["items"][2];
    assert!(item["resolved_at"].is_string());
    let keys: Vec<&String> = item.as_object().unwrap().keys().collect();
    assert!(!keys.iter().any(|k| ["resolution", "resolved_by", "reporter_id", "decision"].contains(&k.as_str())));
}

async fn view(app: &TestApp, token: &str, path: &str) -> Value {
    let (s, _, v) = app.bearer(Method::GET, path, token, None).await;
    assert_eq!(s, StatusCode::OK, "{v}");
    v
}

#[tokio::test]
async fn three_distinct_active_reporters_put_a_photo_under_review() {
    let app = app().await;
    let (_, viewer) = app.active_user("lecteur_test").await;
    assert_eq!(
        app.report_from(ALICE, 1, "photo", PHOTO_BOB).await.0,
        StatusCode::CREATED
    );
    assert_eq!(
        app.report_from(COORD, 2, "photo", PHOTO_BOB).await.0,
        StatusCode::CREATED
    );
    assert_eq!(app.photo_status(PHOTO_BOB, &viewer).await, StatusCode::OK);

    assert_eq!(
        app.report_from(ADMIN, 3, "photo", PHOTO_BOB).await.0,
        StatusCode::CREATED
    );
    for t in [viewer.clone(), app.token(ALICE), app.token(COORD)] {
        assert_eq!(app.photo_status(PHOTO_BOB, &t).await, StatusCode::NOT_FOUND);
    }
    assert_eq!(
        app.photo_status(PHOTO_BOB, &app.token(BOB)).await,
        StatusCode::OK
    );
    assert_eq!(
        app.photo_status(PHOTO_BOB, &app.token(ADMIN)).await,
        StatusCode::OK
    );

    let path = format!("/observations/{OBS_BOB}");
    let seen = view(&app, &viewer, &path).await;
    assert_eq!(seen["photos"].as_array().unwrap().len(), 0);
    assert_eq!(seen["under_review"], false);
    for owner in [BOB, ADMIN] {
        let v = view(&app, &app.token(owner), &path).await;
        assert_eq!(v["photos"][0]["id"], PHOTO_BOB);
        assert_eq!(v["photos"][0]["under_review"], true);
    }
    let list = view(&app, &viewer, "/observations").await;
    let listed = list["items"]
        .as_array()
        .unwrap()
        .iter()
        .find(|o| o["id"] == OBS_BOB)
        .unwrap();
    assert_eq!(listed["photos"].as_array().unwrap().len(), 0);
}

#[tokio::test]
async fn the_threshold_counts_distinct_active_reporters_only() {
    let app = app().await;
    let (_, viewer) = app.active_user("lecteur_test").await;
    let (suspect, suspect_token) = app.active_user("suspect_test").await;
    assert_eq!(
        app.report_from(ALICE, 1, "photo", PHOTO_BOB).await.0,
        StatusCode::CREATED
    );
    assert_eq!(
        app.report_from(ALICE, 2, "photo", PHOTO_BOB).await.0,
        StatusCode::OK
    );
    assert_eq!(
        app.report_from(COORD, 3, "photo", PHOTO_BOB).await.0,
        StatusCode::CREATED
    );
    let (s, _) = app
        .report_as(&suspect_token, &uid(4), "photo", PHOTO_BOB, "spam")
        .await;
    assert_eq!(s, StatusCode::CREATED);
    assert_eq!(
        app.photo_status(PHOTO_BOB, &viewer).await,
        StatusCode::NOT_FOUND
    );

    app.set_status(&suspect, "suspended").await;
    assert_eq!(app.photo_status(PHOTO_BOB, &viewer).await, StatusCode::OK);
    app.set_status(&suspect, "active").await;
    assert_eq!(
        app.photo_status(PHOTO_BOB, &viewer).await,
        StatusCode::NOT_FOUND
    );
    sqlx::query("DELETE FROM users WHERE id = ?")
        .bind(&suspect)
        .execute(&app.state.pool)
        .await
        .unwrap();
    assert_eq!(app.photo_status(PHOTO_BOB, &viewer).await, StatusCode::OK);
}

async fn video_visible_to(app: &TestApp, user: &str) -> bool {
    let mut conn = app.state.pool.acquire().await.unwrap();
    let actor = load_actor(&mut conn, user).await.unwrap().unwrap();
    media_visible(&mut conn, &actor, Target::Video, VIDEO_BOB)
        .await
        .unwrap()
}

#[tokio::test]
async fn a_video_under_review_stays_visible_to_its_author_and_admins_only() {
    let app = app().await;
    assert!(video_visible_to(&app, ALICE).await);
    for (n, u) in [(1, ALICE), (2, COORD), (3, ADMIN)] {
        assert_eq!(
            app.report_from(u, n, "video", VIDEO_BOB).await.0,
            StatusCode::CREATED
        );
    }
    assert!(!video_visible_to(&app, ALICE).await);
    assert!(!video_visible_to(&app, COORD).await);
    assert!(video_visible_to(&app, BOB).await);
    assert!(video_visible_to(&app, ADMIN).await);
}

#[tokio::test]
async fn observation_notes_and_nest_remarks_are_hidden_but_never_positions_or_status() {
    let app = app().await;
    sqlx::query("UPDATE observations SET notes = 'note de test' WHERE id = ?")
        .bind(OBS_BOB)
        .execute(&app.state.pool)
        .await
        .unwrap();
    sqlx::query("UPDATE nests SET remarks = 'remarque de test' WHERE id = ?")
        .bind(NEST)
        .execute(&app.state.pool)
        .await
        .unwrap();
    let (_, other) = app.active_user("lecteur_test").await;
    let obs_path = format!("/observations/{OBS_BOB}");
    let nest_path = format!("/nests/{NEST}");
    assert_eq!(view(&app, &other, &obs_path).await["notes"], "note de test");
    assert_eq!(
        view(&app, &app.token(COORD), &nest_path).await["remarks"],
        "remarque de test"
    );

    for (n, u) in [(1, ALICE), (2, COORD), (3, ADMIN)] {
        assert_eq!(
            app.report_from(u, n, "observation", OBS_BOB).await.0,
            StatusCode::CREATED
        );
    }
    for (n, u) in [(4, BOB), (5, ADMIN)] {
        assert_eq!(
            app.report_from(u, n, "nest", NEST).await.0,
            StatusCode::CREATED
        );
    }
    assert_eq!(
        app.report_as(&other, &uid(6), "nest", NEST, "spam").await.0,
        StatusCode::CREATED
    );

    let seen = view(&app, &other, &obs_path).await;
    assert_eq!(
        (seen["notes"].clone(), seen["under_review"].clone()),
        (json!(""), json!(true))
    );
    assert_eq!(
        seen["species"],
        view(&app, &app.token(BOB), &obs_path).await["species"]
    );
    assert_eq!(
        seen["lat"],
        view(&app, &app.token(BOB), &obs_path).await["lat"]
    );
    for owner in [BOB, ADMIN] {
        assert_eq!(
            view(&app, &app.token(owner), &obs_path).await["notes"],
            "note de test"
        );
    }
    let coord = view(&app, &app.token(COORD), &nest_path).await;
    assert_eq!(coord["remarks"], Value::Null);
    assert_eq!(coord["under_review"], true);
    assert_eq!(coord["status"], "located");
    assert!(coord["lat"].is_number());
    for owner in [ALICE, ADMIN] {
        assert_eq!(
            view(&app, &app.token(owner), &nest_path).await["remarks"],
            "remarque de test"
        );
    }
    let list = view(&app, &app.token(COORD), "/nests").await;
    let item = list["items"]
        .as_array()
        .unwrap()
        .iter()
        .find(|n| n["id"] == NEST)
        .unwrap();
    assert_eq!(item["remarks"], Value::Null);
}

#[tokio::test]
async fn a_user_report_never_hides_anything() {
    let app = app().await;
    for (n, u) in [(1, ALICE), (2, COORD), (3, ADMIN)] {
        assert_eq!(
            app.report_from(u, n, "user", BOB).await.0,
            StatusCode::CREATED
        );
    }
    let (_, v) = app.get(&format!("/users/{BOB}"), ALICE).await;
    assert_eq!(v["pseudonym"], "bob_test");
    let (_, g) = app.get("/admin/reports", ADMIN).await;
    assert_eq!(g["items"][0]["under_review"], false);
    assert_eq!(g["items"][0]["open_count"], 3);
    let (_, o) = app.get(&format!("/observations/{OBS_BOB}"), ALICE).await;
    assert_eq!(o["under_review"], false);
}

#[tokio::test]
async fn reports_and_blocks_are_in_the_data_export_but_never_reports_about_me() {
    let app = app().await;
    assert_eq!(
        app.report_from(ALICE, 1, "user", BOB).await.0,
        StatusCode::CREATED
    );
    let (s, _) = app
        .put(&format!("/me/blocks/{BOB}"), ALICE, json!({}))
        .await;
    assert_eq!(s, StatusCode::OK);
    let (_, mine) = app.get("/me/export", ALICE).await;
    assert_eq!(mine["reports"][0]["target_id"], BOB);
    assert_eq!(mine["blocks"][0]["user_id"], BOB);
    assert!(mine["terms_acceptances"][0]["terms_version"].is_string());
    let (_, bobs) = app.get("/me/export", BOB).await;
    assert_eq!(bobs["reports"].as_array().unwrap().len(), 0);
    assert_eq!(bobs["blocks"].as_array().unwrap().len(), 0);
    let raw = bobs.to_string();
    assert!(!raw.contains("alice_test") && !raw.contains(&uid(70001)));
}
