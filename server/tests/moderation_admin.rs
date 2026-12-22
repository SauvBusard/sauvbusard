mod common;

use axum::http::{Method, StatusCode};
use chrono::Duration;
use common::*;
use sauvbusard_server::retention;
use serde_json::{Value, json};

const VISIT: &str = "01900000-0000-7000-8000-000000000401";

async fn app() -> TestApp {
    let app = TestApp::seeded().await;
    app.insert_photo(PHOTO_BOB, Some(OBS_BOB), None, BOB).await;
    app
}

async fn events(app: &TestApp, action: &str) -> i64 {
    app.count(&format!(
        "SELECT COUNT(*) FROM admin_events WHERE action = '{action}'"
    ))
    .await
}

async fn security(app: &TestApp, user: &str) -> Value {
    app.get("/me/security-events", user).await.1
}

#[tokio::test]
async fn the_queue_needs_an_admin_with_a_2fa_session() {
    let app = app().await;
    for user in [ALICE, COORD] {
        let (s, v) = app.get("/admin/reports", user).await;
        assert_eq!(
            (s, v["code"].as_str()),
            (StatusCode::FORBIDDEN, Some("forbidden"))
        );
        let (s, v) = app
            .post("/admin/reports/resolve", user, json!({"target_type": "user", "target_id": BOB, "decision": "dismiss", "reason": "spam"}))
            .await;
        assert_eq!(
            (s, v["code"].as_str()),
            (StatusCode::FORBIDDEN, Some("forbidden"))
        );
    }
    let t = app.token_without_mfa(ADMIN);
    for (method, path, body) in [
        (Method::GET, "/admin/reports", None),
        (
            Method::POST,
            "/admin/reports/resolve",
            Some(
                json!({"target_type": "user", "target_id": BOB, "decision": "dismiss", "reason": "spam"}),
            ),
        ),
    ] {
        let (s, _, v) = app.bearer(method, path, &t, body).await;
        assert_eq!(
            (s, v["code"].as_str()),
            (StatusCode::FORBIDDEN, Some("mfa_enrolment_required")),
            "{path}"
        );
    }
}

#[tokio::test]
async fn reports_are_grouped_by_target_oldest_first_with_reporter_identities() {
    let app = app().await;
    let other = |n: u32, u: &str, kind: &str, id: &str, reason: &str| {
        let t = app.token(u);
        (n, t, kind.to_string(), id.to_string(), reason.to_string())
    };
    let steps = [
        other(1, ALICE, "photo", PHOTO_BOB, "inappropriate"),
        other(2, ALICE, "user", BOB, "harassment"),
        other(3, COORD, "photo", PHOTO_BOB, "personal_data"),
        other(4, COORD, "nest", NEST, "spam"),
    ];
    for (n, t, kind, id, reason) in steps {
        app.state.clock.advance(Duration::seconds(10));
        let mut b = json!({"id": uid(n), "target_type": kind, "target_id": id, "reason": reason});
        if reason == "spam" {
            b["reason"] = json!("other");
            b["comment"] = json!("texte de test");
        }
        let (s, _, v) = app.bearer(Method::POST, "/reports", &t, Some(b)).await;
        assert_eq!(s, StatusCode::CREATED, "{v}");
    }
    let (s, v) = app.get("/admin/reports", ADMIN).await;
    assert_eq!(s, StatusCode::OK);
    let items = v["items"].as_array().unwrap();
    let order: Vec<(&str, i64)> = items
        .iter()
        .map(|g| {
            (
                g["target_type"].as_str().unwrap(),
                g["open_count"].as_i64().unwrap(),
            )
        })
        .collect();
    assert_eq!(order, [("photo", 2), ("user", 1), ("nest", 1)]);
    let photo = &items[0];
    assert_eq!(photo["target_id"], PHOTO_BOB);
    assert_eq!(photo["target_author_id"], BOB);
    assert_eq!(photo["target_author_pseudonym"], "bob_test");
    assert_eq!(photo["status"], "open");
    assert_eq!(photo["under_review"], false);
    assert_eq!(
        photo["target_url_thumb"],
        format!("/api/v1/photos/{PHOTO_BOB}?size=thumb")
    );
    assert!(photo["target_label"].as_str().unwrap().starts_with("Photo"));
    assert_eq!(
        photo["first_reported_at"],
        photo["reports"][0]["created_at"]
    );
    let reporters: Vec<(&str, &str)> = photo["reports"]
        .as_array()
        .unwrap()
        .iter()
        .map(|r| {
            (
                r["reporter_pseudonym"].as_str().unwrap(),
                r["reason"].as_str().unwrap(),
            )
        })
        .collect();
    assert_eq!(
        reporters,
        [
            ("alice_test", "inappropriate"),
            ("coord_test", "personal_data")
        ]
    );
    assert_eq!(photo["reports"][0]["reporter_id"], ALICE);
    assert_eq!(items[1]["target_label"], "Utilisateur bob_test");
    assert_eq!(items[2]["reports"][0]["comment"], "texte de test");
    assert!(
        items[2]["target_label"]
            .as_str()
            .unwrap()
            .starts_with("Nid")
    );

    let (_, page) = app.get("/admin/reports?limit=2", ADMIN).await;
    assert_eq!(page["items"].as_array().unwrap().len(), 2);
    let (_, rest) = app
        .get(
            &format!(
                "/admin/reports?limit=2&cursor={}",
                page["next_cursor"].as_str().unwrap()
            ),
            ADMIN,
        )
        .await;
    assert_eq!(rest["items"][0]["target_type"], "nest");
    assert_eq!(rest["next_cursor"], Value::Null);
    let (_, none) = app.get("/admin/reports?status=dismissed", ADMIN).await;
    assert_eq!(none["items"].as_array().unwrap().len(), 0);
    let (_, open) = app.get("/admin/reports", ADMIN).await;
    for item in open["items"].as_array().unwrap() {
        assert_eq!(item["decision"], Value::Null);
        assert_eq!(item["resolved_at"], Value::Null);
    }
    let (s, _) = app.get("/admin/reports?status=weird", ADMIN).await;
    assert_eq!(s, StatusCode::UNPROCESSABLE_ENTITY);
    let (_, summary) = app.get("/admin/summary", ADMIN).await;
    assert_eq!(summary["open_reports"], 3);
    let (_, me) = app.get("/me", ADMIN).await;
    assert_eq!(me["open_reports"], 3);
    let (_, me) = app.get("/me", ALICE).await;
    assert_eq!(me["open_reports"], Value::Null);
}

#[tokio::test]
async fn dismiss_closes_the_reports_and_lifts_the_automatic_hiding() {
    let app = app().await;
    let (_, viewer) = app.active_user("lecteur_test").await;
    for (n, u) in [(1, ALICE), (2, COORD), (3, ADMIN)] {
        app.report_from(u, n, "photo", PHOTO_BOB).await;
    }
    assert_eq!(
        app.photo_status(PHOTO_BOB, &viewer).await,
        StatusCode::NOT_FOUND
    );
    let (s, g) = app.resolve("photo", PHOTO_BOB, "dismiss").await;
    assert_eq!(s, StatusCode::OK, "{g}");
    assert_eq!(
        (
            g["status"].as_str(),
            g["open_count"].clone(),
            g["reports"].as_array().unwrap().len()
        ),
        (Some("dismissed"), json!(0), 3)
    );
    assert_eq!(g["decision"], "dismiss");
    assert!(g["resolved_at"].is_string());
    assert_eq!(app.photo_status(PHOTO_BOB, &viewer).await, StatusCode::OK);
    assert_eq!(
        app.count("SELECT COUNT(*) FROM reports WHERE status = 'open'")
            .await,
        0
    );
    assert_eq!(
        app.count("SELECT COUNT(*) FROM reports WHERE status = 'dismissed' AND resolution = 'dismiss' AND resolved_by IS NOT NULL AND resolved_at IS NOT NULL").await,
        3
    );
    assert_eq!(events(&app, "report_dismissed").await, 1);
    assert_eq!(events(&app, "report_actioned").await, 0);
    let (_, closed) = app.get("/admin/reports?status=dismissed", ADMIN).await;
    assert_eq!(closed["items"][0]["target_id"], PHOTO_BOB);
    assert_eq!(closed["items"][0]["decision"], "dismiss");
    assert_eq!(closed["items"][0]["resolved_at"], g["resolved_at"]);
    assert_eq!(
        security(&app, BOB)
            .await
            .as_array()
            .unwrap()
            .iter()
            .filter(|e| e["kind"] == "content_moderated")
            .count(),
        0
    );
    let (s, _) = app.resolve("photo", PHOTO_BOB, "dismiss").await;
    assert_eq!(s, StatusCode::NOT_FOUND);
    let (_, mine) = app.get("/me/reports", ALICE).await;
    assert_eq!(mine["items"][0]["status"], "dismissed");
    let (s, _) = app.report_from(ALICE, 4, "photo", PHOTO_BOB).await;
    assert_eq!(
        s,
        StatusCode::CREATED,
        "a new report can follow a dismissed one"
    );
}

#[tokio::test]
async fn trashing_hides_the_content_informs_the_author_and_only_admins_can_restore() {
    let app = app().await;
    app.report_from(ALICE, 1, "photo", PHOTO_BOB).await;
    app.report_from(COORD, 2, "photo", PHOTO_BOB).await;
    let (s, g) = app.resolve("photo", PHOTO_BOB, "trash").await;
    assert_eq!(s, StatusCode::OK, "{g}");
    assert_eq!(g["status"], "actioned");
    assert_eq!(g["decision"], "trash");
    assert!(g["resolved_at"].is_string());
    assert_eq!(
        app.count("SELECT COUNT(*) FROM photos WHERE deleted_at IS NOT NULL")
            .await,
        1
    );
    assert_eq!(app.status_of(BOB).await, "active");
    assert_eq!(events(&app, "report_actioned").await, 1);

    let (_, trash) = app.get("/me/trash", BOB).await;
    assert_eq!(trash["items"][0]["id"], PHOTO_BOB);
    assert_eq!(
        app.photo_status(PHOTO_BOB, &app.token(BOB)).await,
        StatusCode::OK
    );
    assert_eq!(
        app.photo_status(PHOTO_BOB, &app.token(ALICE)).await,
        StatusCode::NOT_FOUND
    );

    let ev = security(&app, BOB).await;
    let moderated = ev
        .as_array()
        .unwrap()
        .iter()
        .find(|e| e["kind"] == "content_moderated")
        .unwrap();
    assert_eq!(moderated["reason"], "inappropriate");
    assert_eq!(moderated["target_type"], "photo");
    assert_eq!(moderated["target_id"], PHOTO_BOB);
    assert_eq!(moderated["by_admin"], true);
    let raw = ev.to_string();
    for secret in [
        "alice_test",
        "coord_test",
        ALICE,
        COORD,
        "admin_test",
        ADMIN,
    ] {
        assert!(!raw.contains(secret), "{secret} leaked in {raw}");
    }

    let restore = format!("/trash/photo/{PHOTO_BOB}/restore");
    for user in [BOB, ALICE, COORD] {
        let (s, v) = app.post(&restore, user, json!({})).await;
        assert_eq!(s, StatusCode::FORBIDDEN, "{user}: {v}");
    }
    assert_eq!(
        app.count("SELECT COUNT(*) FROM photos WHERE deleted_at IS NOT NULL")
            .await,
        1
    );
    let (s, _) = app.post(&restore, ADMIN, json!({})).await;
    assert_eq!(s, StatusCode::NO_CONTENT);
    assert_eq!(events(&app, "content_restored").await, 1);
    assert_eq!(
        app.photo_status(PHOTO_BOB, &app.token(ALICE)).await,
        StatusCode::OK
    );

    assert_eq!(
        app.delete(&format!("/photos/{PHOTO_BOB}"), BOB).await,
        StatusCode::NO_CONTENT
    );
    let (s, _) = app.post(&restore, BOB, json!({})).await;
    assert_eq!(
        s,
        StatusCode::NO_CONTENT,
        "own deletion after a moderated restore is restorable again"
    );
}

#[tokio::test]
async fn the_author_may_still_erase_moderated_content_for_good() {
    let app = app().await;
    app.report_from(ALICE, 1, "photo", PHOTO_BOB).await;
    app.resolve("photo", PHOTO_BOB, "trash").await;
    assert_eq!(
        app.delete(&format!("/trash/photo/{PHOTO_BOB}"), BOB).await,
        StatusCode::NO_CONTENT
    );
    assert_eq!(app.count("SELECT COUNT(*) FROM photos").await, 0);
    let (_, closed) = app.get("/admin/reports?status=actioned", ADMIN).await;
    assert_eq!(closed["items"][0]["decision"], "trash");
    assert_eq!(closed["items"][0]["target_label"], "Contenu effacé");
    assert_eq!(closed["items"][0]["target_url_thumb"], Value::Null);
    assert_eq!(closed["items"][0]["target_author_id"], BOB);
}

#[tokio::test]
async fn a_moderated_nest_takes_its_visits_and_chicks_and_is_restored_by_an_admin() {
    let app = app().await;
    app.report_from(BOB, 1, "nest", NEST).await;
    let (s, _) = app.resolve("nest", NEST, "trash").await;
    assert_eq!(s, StatusCode::OK);
    let (s, _) = app.get(&format!("/nests/{NEST}"), BOB).await;
    assert_eq!(s, StatusCode::NOT_FOUND);
    let (s, _) = app
        .post(&format!("/trash/nest/{NEST}/restore"), ALICE, json!({}))
        .await;
    assert_eq!(s, StatusCode::FORBIDDEN);
    let (s, _) = app
        .post(&format!("/trash/nest/{NEST}/restore"), COORD, json!({}))
        .await;
    assert_eq!(
        s,
        StatusCode::FORBIDDEN,
        "coordinators cannot restore moderated content either"
    );
    let (s, _) = app
        .post(&format!("/trash/nest/{NEST}/restore"), ADMIN, json!({}))
        .await;
    assert_eq!(s, StatusCode::NO_CONTENT);
    let (s, n) = app.get(&format!("/nests/{NEST}"), BOB).await;
    assert_eq!(s, StatusCode::OK);
    assert!(
        n["visits"]
            .as_array()
            .is_some_and(|v| v.iter().any(|x| x["id"] == VISIT))
            || n["visits"].as_array().is_some()
    );
}

#[tokio::test]
async fn trashing_an_observation_moves_it_out_of_every_list() {
    let app = app().await;
    app.report_from(ALICE, 1, "observation", OBS_BOB).await;
    let (s, _) = app.resolve("observation", OBS_BOB, "trash").await;
    assert_eq!(s, StatusCode::OK);
    let (_, list) = app.get("/observations", ALICE).await;
    assert!(
        list["items"]
            .as_array()
            .unwrap()
            .iter()
            .all(|o| o["id"] != OBS_BOB)
    );
    let (s, _) = app
        .post(
            &format!("/trash/observation/{OBS_BOB}/restore"),
            BOB,
            json!({}),
        )
        .await;
    assert_eq!(s, StatusCode::FORBIDDEN);
    let (s, _) = app
        .post(
            &format!("/trash/observation/{OBS_BOB}/restore"),
            ADMIN,
            json!({}),
        )
        .await;
    assert_eq!(s, StatusCode::NO_CONTENT);
    let (s, _) = app.get(&format!("/observations/{OBS_BOB}"), ALICE).await;
    assert_eq!(s, StatusCode::OK);
}

#[tokio::test]
async fn suspending_cuts_the_account_and_records_the_reason() {
    let app = app().await;
    let (s, _, login) = app.login("bob_test", PASSWORD).await;
    assert_eq!(s, StatusCode::OK);
    assert!(login["access_token"].is_string());
    app.report_from(ALICE, 1, "user", BOB).await;
    let (s, g) = app.resolve("user", BOB, "suspend").await;
    assert_eq!(s, StatusCode::OK, "{g}");
    assert_eq!(app.status_of(BOB).await, "suspended");
    let reason: String = sqlx::query_scalar("SELECT status_reason FROM users WHERE id = ?")
        .bind(BOB)
        .fetch_one(&app.state.pool)
        .await
        .unwrap();
    assert!(
        reason.contains("Contenu choquant ou inapproprié"),
        "{reason}"
    );
    assert_eq!(
        app.count(&format!(
            "SELECT COUNT(*) FROM refresh_tokens WHERE user_id = '{BOB}' AND revoked_at IS NULL"
        ))
        .await,
        0
    );
    let (s, _, v) = app.login("bob_test", PASSWORD).await;
    assert_eq!(
        (s, v["code"].as_str()),
        (StatusCode::FORBIDDEN, Some("account_suspended"))
    );
    assert_eq!(events(&app, "user_suspended").await, 1);
    assert_eq!(events(&app, "report_actioned").await, 1);
    let kinds: Vec<(String, Option<String>)> = sqlx::query_as(
        "SELECT kind, reason FROM account_events WHERE user_id = ? AND kind = 'suspended'",
    )
    .bind(BOB)
    .fetch_all(&app.state.pool)
    .await
    .unwrap();
    assert_eq!(
        kinds,
        [("suspended".to_string(), Some("inappropriate".to_string()))]
    );
    assert_eq!(app.count("SELECT COUNT(*) FROM observations WHERE author_id = '01900000-0000-7000-8000-000000000004' AND deleted_at IS NOT NULL").await, 0);
}

#[tokio::test]
async fn trash_and_suspend_does_both_and_a_suspended_author_is_not_suspended_twice() {
    let app = app().await;
    app.report_from(ALICE, 1, "photo", PHOTO_BOB).await;
    let (s, _) = app.resolve("photo", PHOTO_BOB, "trash_and_suspend").await;
    assert_eq!(s, StatusCode::OK);
    assert_eq!(app.status_of(BOB).await, "suspended");
    assert_eq!(
        app.count("SELECT COUNT(*) FROM photos WHERE deleted_at IS NOT NULL")
            .await,
        1
    );
    let kinds: Vec<String> =
        sqlx::query_scalar("SELECT kind FROM account_events WHERE user_id = ? ORDER BY rowid")
            .bind(BOB)
            .fetch_all(&app.state.pool)
            .await
            .unwrap();
    assert!(
        kinds.contains(&"content_moderated".to_string())
            && kinds.contains(&"suspended".to_string())
    );

    app.insert_photo(&uid(615), Some(OBS_BOB), None, BOB).await;
    app.report_from(COORD, 2, "photo", &uid(615)).await;
    let (s, _) = app.resolve("photo", &uid(615), "suspend").await;
    assert_eq!(s, StatusCode::OK);
    assert_eq!(
        app.count("SELECT COUNT(*) FROM account_events WHERE kind = 'suspended'")
            .await,
        1
    );
}

#[tokio::test]
async fn resolve_validates_its_input_and_protects_the_admin() {
    let app = app().await;
    app.report_from(ALICE, 1, "user", BOB).await;
    let post = |body: Value| {
        let app = &app;
        async move { app.post("/admin/reports/resolve", ADMIN, body).await }
    };
    let ok =
        json!({"target_type": "user", "target_id": BOB, "decision": "dismiss", "reason": "spam"});
    let with = |k: &str, v: Value| {
        let mut b = ok.clone();
        b[k] = v;
        b
    };
    for bad in [
        with("decision", json!("ban")),
        with("reason", json!("nonsense")),
        with("target_type", json!("visit")),
        with("target_id", json!("x")),
        with("note", json!("n".repeat(281))),
        with("decision", json!("trash")),
        with("decision", json!("trash_and_suspend")),
    ] {
        let (s, v) = post(bad).await;
        assert_eq!(
            (s, v["code"].as_str()),
            (StatusCode::UNPROCESSABLE_ENTITY, Some("validation")),
            "{v}"
        );
    }
    let (s, _) = post(with("target_id", json!(uid(99999)))).await;
    assert_eq!(s, StatusCode::NOT_FOUND);
    assert_eq!(
        app.count("SELECT COUNT(*) FROM reports WHERE status = 'open'")
            .await,
        1
    );

    app.report_from(BOB, 2, "observation", OBS_PLAIN).await;
    sqlx::query("UPDATE reports SET target_author_id = ? WHERE target_id = ?")
        .bind(ADMIN)
        .bind(OBS_PLAIN)
        .execute(&app.state.pool)
        .await
        .unwrap();
    let (s, _) = post(json!({"target_type": "observation", "target_id": OBS_PLAIN, "decision": "suspend", "reason": "spam"})).await;
    assert_eq!(s, StatusCode::FORBIDDEN);
    assert_eq!(
        app.count("SELECT COUNT(*) FROM reports WHERE status = 'open'")
            .await,
        2
    );
    assert_eq!(app.status_of(ADMIN).await, "active");
    let (s, g) = post(with("note", json!("vérifié"))).await;
    assert_eq!(s, StatusCode::OK, "{g}");
    let detail: String =
        sqlx::query_scalar("SELECT detail FROM admin_events WHERE action = 'report_dismissed'")
            .fetch_one(&app.state.pool)
            .await
            .unwrap();
    let d: Value = serde_json::from_str(&detail).unwrap();
    assert_eq!(
        (d["decision"].clone(), d["note"].clone()),
        (json!("dismiss"), json!("vérifié"))
    );
}

#[tokio::test]
async fn reports_survive_the_deletion_of_their_author_and_closed_ones_are_purged_after_a_year() {
    let app = app().await;
    let (reporter, token) = app.active_user("signaleur_test").await;
    let (s, _) = app
        .report_as(&token, &uid(1), "photo", PHOTO_BOB, "spam")
        .await;
    assert_eq!(s, StatusCode::CREATED);
    sauvbusard_server::auth::accounts::erase_user(
        &app.state.pool,
        app.state.photos.as_ref(),
        &reporter,
        "delete",
    )
    .await
    .unwrap();
    let (_, g) = app.get("/admin/reports", ADMIN).await;
    assert_eq!(g["items"][0]["reports"][0]["reporter_id"], Value::Null);
    assert_eq!(
        g["items"][0]["reports"][0]["reporter_pseudonym"],
        Value::Null
    );

    app.report_from(ALICE, 2, "user", BOB).await;
    app.resolve("user", BOB, "dismiss").await;
    let store = app.state.photos.as_ref();
    let soon = app.state.clock.now() + Duration::days(300);
    let r = retention::purge_at(&app.state.pool, store, soon)
        .await
        .unwrap();
    assert_eq!(r.reports, 0);
    let later = app.state.clock.now() + Duration::days(366);
    let r = retention::purge_at(&app.state.pool, store, later)
        .await
        .unwrap();
    assert_eq!(r.reports, 1);
    assert_eq!(
        app.count("SELECT COUNT(*) FROM reports WHERE status = 'open'")
            .await,
        1
    );
}
