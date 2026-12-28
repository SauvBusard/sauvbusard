mod common;

use axum::http::{Method, StatusCode};
use common::{ADMIN, ALICE, BOB, COORD, NEST, OBS_BOB, OBS_PLAIN, PASSWORD, TestApp, obs, uid};
use serde_json::{Value, json};

type VersionRow = (String, String, i64, String, Option<String>, String, String);

const VISIT: &str = "01900000-0000-7000-8000-000000000401";
const CHICK: &str = "01900000-0000-7000-8000-000000000501";
const OBS_BOB_2: &str = "01900000-0000-7000-8000-000000000212";

async fn versions(app: &TestApp, path: &str, user: &str) -> Value {
    let (s, v) = app.get(&format!("{path}/versions"), user).await;
    assert_eq!(s, StatusCode::OK, "{path}: {v}");
    v
}

fn kinds(list: &Value) -> Vec<String> {
    list["items"]
        .as_array()
        .expect("items")
        .iter()
        .rev()
        .map(|i| i["kind"].as_str().unwrap_or_default().to_string())
        .collect()
}

async fn edit(app: &TestApp, id: &str, user: &str, change: impl FnOnce(&mut Value)) {
    let (s, mut record) = app.get(&format!("/observations/{id}"), user).await;
    assert_eq!(s, StatusCode::OK, "{record}");
    change(&mut record);
    let etag = format!("\"{}\"", record["updated_at"].as_str().expect("updated_at"));
    let (s, _, v) = app
        .send_h(
            Method::PUT,
            &format!("/api/v1/observations/{id}"),
            &[
                ("authorization", &format!("Bearer {}", app.token(user))),
                ("if-match", &etag),
            ],
            Some(record),
        )
        .await;
    assert_eq!(s, StatusCode::OK, "{v}");
}

async fn revert(
    app: &TestApp,
    path: &str,
    n: i64,
    if_match: Option<i64>,
    user: &str,
    token: Option<String>,
) -> (StatusCode, Value) {
    let token = token.unwrap_or_else(|| app.token(user));
    let auth = format!("Bearer {token}");
    let tag = if_match.map(|m| format!("\"{m}\""));
    let mut headers = vec![("authorization", auth.as_str())];
    if let Some(t) = &tag {
        headers.push(("if-match", t.as_str()));
    }
    let (s, _, v) = app
        .send_h(
            Method::POST,
            &format!("/api/v1{path}/versions/{n}/restore"),
            &headers,
            Some(json!({"reason": "Erreur de saisie"})),
        )
        .await;
    (s, v)
}

fn field_day(n: u32, date: &str, km: i64) -> Value {
    json!({
        "id": uid(n),
        "created_at": "2026-06-01T08:00:00Z",
        "updated_at": "2026-06-01T08:00:00Z",
        "day": date,
        "km": km,
        "duration_min": 240,
        "mode": "car",
        "notes": "Motif fictif",
    })
}

async fn open_contexts(app: &TestApp) -> i64 {
    app.count("SELECT COUNT(*) FROM change_context").await
}

#[tokio::test]
async fn every_mutation_path_writes_a_version_with_its_actor_and_channel() {
    let app = TestApp::seeded().await;
    let id = uid(9001);
    let (s, v) = app
        .post("/observations", ALICE, obs(&id, "2026-06-01T08:00:00Z"))
        .await;
    assert_eq!(s, StatusCode::CREATED, "{v}");
    edit(&app, &id, ALICE, |r| r["count"] = json!(3)).await;
    assert_eq!(
        app.delete(&format!("/observations/{id}"), ALICE).await,
        StatusCode::NO_CONTENT
    );
    let (s, _) = app
        .post(
            &format!("/trash/observation/{id}/restore"),
            ALICE,
            json!({}),
        )
        .await;
    assert_eq!(s, StatusCode::NO_CONTENT);
    let list = versions(&app, &format!("/observations/{id}"), ALICE).await;
    assert_eq!(kinds(&list), ["create", "update", "trash", "restore"]);
    assert_eq!(list["current_version"], 4);
    assert_eq!(list["can_revert"], false);
    let update = &list["items"][2];
    assert_eq!(update["actor_id"], ALICE);
    assert_eq!(update["actor_pseudonym"], "alice_test");
    assert_eq!(update["actor_role"], "confirmed_observer");
    assert_eq!(update["via"], "app");
    assert_eq!(update["summary"], "Effectif : 1 → 3");
    assert_eq!(update["changes"][0]["field"], "count");

    let mut same = obs(&id, "2026-06-30T08:00:00Z");
    same["count"] = json!(3);
    let (s, v) = app
        .post("/sync/push", ALICE, json!({"observations": [same]}))
        .await;
    assert_eq!(s, StatusCode::OK, "{v}");
    assert_eq!(
        versions(&app, &format!("/observations/{id}"), ALICE).await["current_version"],
        4
    );

    let mut nest = app.get(&format!("/nests/{NEST}"), COORD).await.1;
    nest["eggs_count"] = json!(5);
    nest["updated_at"] = json!("2026-06-25T08:00:00Z");
    let (s, v) = app.put(&format!("/nests/{NEST}"), COORD, nest).await;
    assert_eq!(s, StatusCode::OK, "{v}");
    let list = versions(&app, &format!("/nests/{NEST}"), COORD).await;
    let top = &list["items"][0];
    assert_eq!(top["actor_role"], "confirmed_observer");
    assert_eq!(top["summary"], "Œufs : — → 5");
    assert!(
        !list.to_string().contains("agriculteur-fictif"),
        "the farmer contact is never versioned"
    );

    assert_eq!(
        app.delete(&format!("/nests/{NEST}"), ALICE).await,
        StatusCode::NO_CONTENT
    );
    for path in [
        format!("/nest-visits/{VISIT}"),
        format!("/nest-chicks/{CHICK}"),
    ] {
        assert_eq!(
            kinds(&versions(&app, &path, ALICE).await)
                .last()
                .map(String::as_str),
            Some("trash")
        );
    }

    app.insert_photo(&uid(9101), Some(OBS_PLAIN), None, ALICE)
        .await;
    assert_eq!(
        app.delete(&format!("/photos/{}", uid(9101)), ALICE).await,
        StatusCode::NO_CONTENT
    );
    let photo = versions(&app, &format!("/photos/{}", uid(9101)), ALICE).await;
    assert_eq!(kinds(&photo), ["create", "trash"]);
    assert_eq!(photo["items"][0]["actor_id"], ALICE);

    app.insert_video(&uid(9102), OBS_BOB, BOB, 1000, 100).await;
    app.report_from(ALICE, 1, "video", &uid(9102)).await;
    let (s, v) = app.resolve("video", &uid(9102), "trash").await;
    assert_eq!(s, StatusCode::OK, "{v}");
    let video = versions(&app, &format!("/videos/{}", uid(9102)), BOB).await;
    assert_eq!(kinds(&video), ["create", "trash"]);
    assert_eq!(video["items"][0]["via"], "admin");
    assert_eq!(video["items"][0]["actor_id"], ADMIN);

    let (_, _, login) = app.login("bob_test", PASSWORD).await;
    let token = login["access_token"].as_str().expect("token").to_string();
    sqlx::query("UPDATE refresh_tokens SET web = 1 WHERE user_id = ?")
        .bind(BOB)
        .execute(&app.state.pool)
        .await
        .expect("web");
    let (s, _, record) = app
        .bearer(
            Method::GET,
            &format!("/observations/{OBS_BOB}"),
            &token,
            None,
        )
        .await;
    assert_eq!(s, StatusCode::OK);
    let mut record = record;
    record["count"] = json!(4);
    record["updated_at"] = json!("2026-06-26T08:00:00Z");
    let (s, _, v) = app
        .bearer(
            Method::PUT,
            &format!("/observations/{OBS_BOB}"),
            &token,
            Some(record),
        )
        .await;
    assert_eq!(s, StatusCode::OK, "{v}");
    assert_eq!(
        versions(&app, &format!("/observations/{OBS_BOB}"), BOB).await["items"][0]["via"],
        "web"
    );

    let (s, _, _) = app
        .bearer(
            Method::DELETE,
            "/me",
            &token,
            Some(json!({"password": PASSWORD, "observations": "delete"})),
        )
        .await;
    assert_eq!(s, StatusCode::ACCEPTED);
    let trashed: i64 = app
        .count(&format!(
            "SELECT COUNT(*) FROM content_versions WHERE entity_id = '{OBS_BOB_2}' AND kind = 'trash' AND actor_id = '{BOB}'"
        ))
        .await;
    assert_eq!(trashed, 1);
    assert_eq!(open_contexts(&app).await, 0);
}

#[tokio::test]
async fn history_is_readable_by_those_who_may_edit_and_reads_are_not_logged() {
    let app = TestApp::seeded().await;
    let path = format!("/observations/{OBS_PLAIN}");
    let (s, v) = app.get(&format!("{path}/versions"), BOB).await;
    assert_eq!(
        (s, v["code"].clone()),
        (StatusCode::FORBIDDEN, json!("forbidden"))
    );
    let (s, _, _) = app
        .bearer(
            Method::GET,
            &format!("{path}/versions"),
            &app.token_without_mfa(ADMIN),
            None,
        )
        .await;
    assert_eq!(s, StatusCode::FORBIDDEN);
    assert_eq!(
        versions(&app, &path, ALICE).await["items"]
            .as_array()
            .map(Vec::len),
        Some(1)
    );
    assert_eq!(versions(&app, &path, ADMIN).await["can_revert"], true);
    versions(&app, &format!("/nests/{NEST}"), COORD).await;
    let audited: i64 = app
        .count(&format!(
            "SELECT COUNT(*) FROM access_audit WHERE actor_id = '{COORD}' AND entity_type = 'nest' AND entity_id = '{NEST}'"
        ))
        .await;
    assert_eq!(audited, 0);
    assert_eq!(app.delete(&path, ALICE).await, StatusCode::NO_CONTENT);
    let (s, _) = app.get(&format!("{path}/versions"), BOB).await;
    assert_eq!(s, StatusCode::NOT_FOUND);
    let (s, _) = app
        .get(
            "/observations/01900000-0000-7000-8000-999999999999/versions",
            ADMIN,
        )
        .await;
    assert_eq!(s, StatusCode::NOT_FOUND);
}

#[tokio::test]
async fn a_revert_writes_a_new_version_equal_to_the_chosen_one_and_keeps_the_later_ones() {
    let app = TestApp::seeded().await;
    let path = format!("/observations/{OBS_PLAIN}");
    edit(&app, OBS_PLAIN, ALICE, |r| r["count"] = json!(3)).await;
    edit(&app, OBS_PLAIN, ALICE, |r| {
        r["breeding_index"] = json!(4);
        r["lat"] = json!(48.6);
    })
    .await;
    let seq_before: i64 = app
        .count(&format!(
            "SELECT seq FROM observations WHERE id = '{OBS_PLAIN}'"
        ))
        .await;
    let (s, v) = revert(&app, &path, 1, Some(3), ADMIN, None).await;
    assert_eq!(s, StatusCode::OK, "{v}");
    assert_eq!(v["version"], 4);
    assert_eq!(v["kind"], "revert");
    assert_eq!(v["reverted_to"], 1);
    assert_eq!(v["reason"], "Erreur de saisie");
    assert_eq!(v["label"], "Retour à la version 1");
    assert_eq!(v["actor_id"], ADMIN);
    assert_eq!(v["via"], "admin");
    let (_, first) = app.get(&format!("{path}/versions/1"), ADMIN).await;
    let (_, now) = app
        .get(&format!("{path}/versions/4?compare_to=1"), ADMIN)
        .await;
    assert_eq!(now["changes"], json!([]));
    for k in [
        "count",
        "breeding_index",
        "lat",
        "lon",
        "species",
        "notes",
        "author_id",
    ] {
        assert_eq!(now["snapshot"][k], first["snapshot"][k], "{k}");
    }
    let (_, record) = app.get(&path, ALICE).await;
    assert_eq!(
        (record["count"].clone(), record["breeding_index"].clone()),
        (json!(1), json!(1))
    );
    assert_eq!(
        (record["lat"].clone(), record["lon"].clone()),
        (json!(48.70123), json!(6.20456))
    );
    assert!(
        app.count(&format!(
            "SELECT seq FROM observations WHERE id = '{OBS_PLAIN}'"
        ))
        .await
            > seq_before
    );
    assert_eq!(
        kinds(&versions(&app, &path, ALICE).await),
        ["create", "update", "update", "revert"]
    );
    let (_, back) = app.get(&format!("{path}/versions/4"), ALICE).await;
    assert_eq!(
        back["summary"],
        "Retour à la version 1 ; Indice : 4 → 1 ; Effectif : 3 → 1 ; Latitude : 48.60000 → 48.70123"
    );
    let events: i64 = app
        .count(&format!(
            "SELECT COUNT(*) FROM admin_events WHERE action = 'content_reverted' AND target_type = 'observation' AND target_id = '{OBS_PLAIN}' AND json_extract(detail, '$.to_version') = 1"
        ))
        .await;
    assert_eq!(events, 1);
    assert_eq!(open_contexts(&app).await, 0);
}

#[tokio::test]
async fn a_revert_needs_the_current_version_in_if_match() {
    let app = TestApp::seeded().await;
    let path = format!("/observations/{OBS_PLAIN}");
    edit(&app, OBS_PLAIN, ALICE, |r| r["count"] = json!(2)).await;
    let (s, v) = revert(&app, &path, 1, None, ADMIN, None).await;
    assert_eq!(
        (s, v["code"].clone()),
        (
            StatusCode::PRECONDITION_REQUIRED,
            json!("precondition_required")
        )
    );
    let (s, v) = revert(&app, &path, 1, Some(1), ADMIN, None).await;
    assert_eq!(
        (s, v["code"].clone()),
        (StatusCode::PRECONDITION_FAILED, json!("stale"))
    );
    assert_eq!(v["server_record"]["current_version"], 2);
    let (s, v) = revert(&app, &path, 2, Some(2), ADMIN, None).await;
    assert_eq!(
        (s, v["code"].clone()),
        (StatusCode::CONFLICT, json!("version_is_current"))
    );
    let (s, _) = revert(&app, &path, 9, Some(2), ADMIN, None).await;
    assert_eq!(s, StatusCode::NOT_FOUND);
    edit(&app, OBS_PLAIN, ALICE, |r| r["count"] = json!(1)).await;
    let (s, v) = revert(&app, &path, 1, Some(3), ADMIN, None).await;
    assert_eq!(
        (s, v["code"].clone()),
        (StatusCode::CONFLICT, json!("version_is_current"))
    );
    assert_eq!(versions(&app, &path, ALICE).await["current_version"], 3);
    assert_eq!(open_contexts(&app).await, 0);
}

#[tokio::test]
async fn only_content_managers_with_a_2fa_session_may_revert() {
    let app = TestApp::seeded().await;
    let path = format!("/nests/{NEST}");
    let mut nest = app.get(&path, ALICE).await.1;
    nest["eggs_count"] = json!(2);
    nest["updated_at"] = json!("2026-06-25T08:00:00Z");
    assert_eq!(app.put(&path, ALICE, nest).await.0, StatusCode::OK);
    for user in [ALICE, COORD, BOB] {
        let (s, v) = revert(&app, &path, 1, Some(2), user, None).await;
        assert_eq!(
            (s, v["code"].clone()),
            (StatusCode::FORBIDDEN, json!("forbidden")),
            "{user}"
        );
    }
    let (s, v) = revert(
        &app,
        &path,
        1,
        Some(2),
        ADMIN,
        Some(app.token_without_mfa(ADMIN)),
    )
    .await;
    assert_eq!(
        (s, v["code"].clone()),
        (StatusCode::FORBIDDEN, json!("mfa_enrolment_required"))
    );
    assert_eq!(versions(&app, &path, ALICE).await["current_version"], 2);

    sqlx::query("UPDATE users SET role = 'data_manager', totp_secret = 'secret', totp_enabled_at = '2026-01-01T00:00:00.000Z' WHERE id = ?")
        .bind(BOB)
        .execute(&app.state.pool)
        .await
        .expect("grade");
    let (s, v) = revert(
        &app,
        &path,
        1,
        Some(2),
        BOB,
        Some(app.token_without_mfa(BOB)),
    )
    .await;
    assert_eq!(
        (s, v["code"].clone()),
        (StatusCode::FORBIDDEN, json!("mfa_enrolment_required"))
    );
    let with_2fa = sauvbusard_server::auth::token::issue_access(
        common::SECRET.as_bytes(),
        BOB,
        "data_manager",
        true,
        "",
        900,
    )
    .expect("token");
    let (s, v) = revert(&app, &path, 1, Some(2), BOB, Some(with_2fa.clone())).await;
    assert_eq!(s, StatusCode::OK, "{v}");
    assert_eq!(versions(&app, &path, ALICE).await["current_version"], 3);
    let (s, _, v) = app
        .send_h(
            Method::POST,
            "/api/v1/admin/versions/bulk-revert",
            &[("authorization", format!("Bearer {with_2fa}").as_str())],
            Some(json!({"actor_id": ALICE, "since": app.state.clock.stamp(), "dry_run": true, "reason": "Essai"})),
        )
        .await;
    assert_eq!(
        (s, v["code"].clone()),
        (StatusCode::FORBIDDEN, json!("forbidden"))
    );
}

#[tokio::test]
async fn a_revert_restores_the_trash_state_children_and_nest_status() {
    let app = TestApp::seeded().await;
    let path = format!("/nests/{NEST}");
    let (s, _) = app
        .post(
            &format!("{path}/status"),
            ALICE,
            json!({"to_status": "marked"}),
        )
        .await;
    assert_eq!(s, StatusCode::OK);
    assert_eq!(app.delete(&path, ALICE).await, StatusCode::NO_CONTENT);
    let list = versions(&app, &path, ADMIN).await;
    assert_eq!(kinds(&list), ["create", "update", "trash"]);
    let (s, v) = revert(&app, &path, 1, Some(3), ADMIN, None).await;
    assert_eq!(s, StatusCode::OK, "{v}");
    let (s, record) = app.get(&path, ALICE).await;
    assert_eq!(s, StatusCode::OK);
    assert_eq!(record["status"], "located");
    for child in ["nest_visits", "nest_chicks"] {
        assert_eq!(
            app.count(&format!(
                "SELECT COUNT(*) FROM {child} WHERE nest_id = '{NEST}' AND deleted_at IS NULL"
            ))
            .await,
            1,
            "{child}"
        );
    }
    let events: i64 = app
        .count(&format!(
            "SELECT COUNT(*) FROM nest_status_events WHERE nest_id = '{NEST}' AND from_status = 'marked' AND to_status = 'located' AND note = 'Retour à la version 1'"
        ))
        .await;
    assert_eq!(events, 1);
    let old_trash: String = sqlx::query_scalar(
        "SELECT json_extract(snapshot, '$.deleted_at') FROM content_versions WHERE entity_id = ? AND version = 3",
    )
    .bind(NEST)
    .fetch_one(&app.state.pool)
    .await
    .expect("stamp");
    app.state.clock.advance(chrono::Duration::days(100));
    let (s, v) = revert(&app, &path, 3, Some(4), ADMIN, None).await;
    assert_eq!(s, StatusCode::OK, "{v}");
    let deleted: String = sqlx::query_scalar("SELECT deleted_at FROM nests WHERE id = ?")
        .bind(NEST)
        .fetch_one(&app.state.pool)
        .await
        .expect("deleted");
    assert!(
        deleted > old_trash,
        "a trash by revert takes the current time, not the old stamp"
    );
    assert_eq!(
        app.count(&format!(
            "SELECT COUNT(*) FROM nest_visits WHERE nest_id = '{NEST}' AND deleted_at IS NOT NULL"
        ))
        .await,
        1
    );

    app.insert_photo(&uid(9201), Some(OBS_PLAIN), None, ALICE)
        .await;
    let photo = format!("/photos/{}", uid(9201));
    assert_eq!(app.delete(&photo, ALICE).await, StatusCode::NO_CONTENT);
    let (s, v) = revert(&app, &photo, 1, Some(2), ADMIN, None).await;
    assert_eq!(s, StatusCode::OK, "{v}");
    assert_eq!(
        app.count(&format!(
            "SELECT COUNT(*) FROM photos WHERE id = '{}' AND deleted_at IS NULL",
            uid(9201)
        ))
        .await,
        1
    );
}

#[tokio::test]
async fn bulk_revert_previews_then_undoes_every_change_of_a_member() {
    let app = TestApp::seeded().await;
    let since = app.state.clock.stamp();
    edit(&app, OBS_BOB, BOB, |r| r["count"] = json!(7)).await;
    edit(&app, OBS_BOB_2, BOB, |r| {
        r["notes"] = json!("Vandale fictif")
    })
    .await;
    let created = uid(9301);
    assert_eq!(
        app.post("/observations", BOB, obs(&created, "2026-06-01T08:00:00Z"))
            .await
            .0,
        StatusCode::CREATED
    );
    let imported = uid(9302);
    let mut conn = app.state.pool.acquire().await.unwrap();
    let bob = sauvbusard_server::domain::actor::load_actor(&mut conn, BOB)
        .await
        .unwrap()
        .expect("bob");
    drop(conn);
    assert_eq!(bob.via, "system");
    sauvbusard_server::domain::observations::write(
        &app.state,
        &bob,
        &obs(&imported, "2026-06-02T08:00:00Z"),
    )
    .await
    .expect("system write");
    edit(&app, OBS_PLAIN, ALICE, |r| r["count"] = json!(2)).await;
    let body = |dry: bool, expected: Option<usize>| json!({"actor_id": BOB, "since": since, "dry_run": dry, "expected_count": expected, "reason": "Jeton compromis"});
    let (s, preview) = app
        .post("/admin/versions/bulk-revert", ADMIN, body(true, None))
        .await;
    assert_eq!(s, StatusCode::OK, "{preview}");
    assert_eq!(preview["count"], 3);
    let actions: Vec<(String, String)> = preview["items"]
        .as_array()
        .expect("items")
        .iter()
        .map(|i| {
            (
                i["entity_id"].as_str().unwrap().to_string(),
                i["action"].as_str().unwrap().to_string(),
            )
        })
        .collect();
    assert!(actions.contains(&(OBS_BOB.to_string(), "revert".to_string())));
    assert!(actions.contains(&(created.clone(), "trash".to_string())));
    assert!(actions.iter().all(|(id, _)| id != &imported));
    assert_eq!(
        app.get(&format!("/observations/{OBS_BOB}"), BOB).await.1["count"],
        7
    );

    let (s, v) = app
        .post("/admin/versions/bulk-revert", ADMIN, body(false, Some(2)))
        .await;
    assert_eq!(
        (s, v["code"].clone()),
        (StatusCode::CONFLICT, json!("preview_outdated"))
    );
    let (s, v) = app
        .post("/admin/versions/bulk-revert", ADMIN, body(false, None))
        .await;
    assert_eq!(s, StatusCode::CONFLICT, "{v}");
    let (s, done) = app
        .post("/admin/versions/bulk-revert", ADMIN, body(false, Some(3)))
        .await;
    assert_eq!(s, StatusCode::OK, "{done}");
    let batch = done["batch_id"].as_str().expect("batch").to_string();
    assert_eq!(
        app.get(&format!("/observations/{OBS_BOB}"), BOB).await.1["count"],
        1
    );
    assert_eq!(
        app.get(&format!("/observations/{OBS_BOB_2}"), BOB).await.1["notes"],
        ""
    );
    assert_eq!(
        app.get(&format!("/observations/{created}"), BOB).await.0,
        StatusCode::NOT_FOUND
    );
    assert_eq!(
        app.get(&format!("/observations/{OBS_PLAIN}"), ALICE)
            .await
            .1["count"],
        2
    );
    assert_eq!(
        app.count(&format!("SELECT COUNT(*) FROM content_versions WHERE batch_id = '{batch}' AND kind = 'revert' AND reason = 'Jeton compromis'")).await,
        3
    );
    assert_eq!(
        app.count(&format!("SELECT COUNT(*) FROM admin_events WHERE action = 'content_bulk_reverted' AND target_type = 'user' AND target_id = '{BOB}' AND json_extract(detail, '$.count') = 3")).await,
        1
    );
    let (_, again) = app
        .post("/admin/versions/bulk-revert", ADMIN, body(true, None))
        .await;
    assert_eq!(again["count"], 0);
    let (s, v) = app
        .post("/admin/versions/bulk-revert", COORD, body(true, None))
        .await;
    assert_eq!(
        (s, v["code"].clone()),
        (StatusCode::FORBIDDEN, json!("forbidden"))
    );
    assert_eq!(open_contexts(&app).await, 0);
}

#[tokio::test]
async fn the_admin_feed_filters_and_pages_the_latest_changes() {
    let app = TestApp::seeded().await;
    let from = app.state.clock.stamp().replace(':', "%3A");
    edit(&app, OBS_PLAIN, ALICE, |r| r["count"] = json!(2)).await;
    edit(&app, OBS_PLAIN, ALICE, |r| r["count"] = json!(3)).await;
    edit(&app, OBS_BOB, BOB, |r| r["count"] = json!(2)).await;
    let (s, page) = app
        .get(
            &format!(
                "/admin/versions?actor_id={ALICE}&entity_type=observation&from={from}&limit=1"
            ),
            ADMIN,
        )
        .await;
    assert_eq!(s, StatusCode::OK, "{page}");
    assert_eq!(page["items"][0]["summary"], "Effectif : 2 → 3");
    assert_eq!(page["items"][0]["current_version"], 3);
    assert_eq!(
        page["items"][0]["entity_label"],
        "Busard Saint-Martin, 14/05/2026"
    );
    let cursor = page["next_cursor"].as_str().expect("cursor");
    let (_, next) = app
        .get(&format!("/admin/versions?actor_id={ALICE}&entity_type=observation&from={from}&limit=1&cursor={cursor}"), ADMIN)
        .await;
    assert_eq!(next["items"][0]["summary"], "Effectif : 1 → 2");
    assert_eq!(next["next_cursor"], Value::Null);
    let (_, all) = app.get("/admin/versions", ADMIN).await;
    assert!(
        all["items"]
            .as_array()
            .expect("items")
            .iter()
            .all(|i| i["kind"] != "initial")
    );
    assert_eq!(
        app.get("/admin/versions", ALICE).await.0,
        StatusCode::FORBIDDEN
    );
    let (s, export) = app.get("/me/export", ALICE).await;
    assert_eq!(s, StatusCode::OK);
    let updates: Vec<&Value> = export["content_changes"]
        .as_array()
        .expect("content_changes")
        .iter()
        .filter(|c| c["entity_id"] == OBS_PLAIN && c["kind"] == "update")
        .collect();
    assert_eq!(updates.len(), 2);
    assert!(updates.iter().all(|c| c.get("snapshot").is_none()));
}

#[tokio::test]
async fn erasing_an_account_anonymises_its_versions_and_deleted_content_loses_its_history() {
    let app = TestApp::seeded().await;
    let mut nest = app.get(&format!("/nests/{NEST}"), COORD).await.1;
    nest["eggs_count"] = json!(5);
    nest["updated_at"] = json!("2026-06-25T08:00:00Z");
    assert_eq!(
        app.put(&format!("/nests/{NEST}"), COORD, nest).await.0,
        StatusCode::OK
    );
    sauvbusard_server::auth::accounts::erase_user(
        &app.state.pool,
        app.state.photos.as_ref(),
        COORD,
        "anonymise",
    )
    .await
    .expect("erase");
    assert_eq!(
        app.count(&format!(
            "SELECT COUNT(*) FROM content_versions WHERE actor_id = '{COORD}'"
        ))
        .await,
        0
    );
    let top = &versions(&app, &format!("/nests/{NEST}"), ALICE).await["items"][0];
    assert_eq!(
        (top["actor_id"].clone(), top["actor_pseudonym"].clone()),
        (Value::Null, Value::Null)
    );

    sauvbusard_server::auth::accounts::erase_user(
        &app.state.pool,
        app.state.photos.as_ref(),
        ALICE,
        "anonymise",
    )
    .await
    .expect("erase");
    assert_eq!(
        app.count(&format!("SELECT COUNT(*) FROM content_versions WHERE actor_id = '{ALICE}' OR snapshot LIKE '%{ALICE}%'")).await,
        0
    );
    assert!(
        app.count(&format!(
            "SELECT COUNT(*) FROM content_versions WHERE entity_id = '{OBS_PLAIN}'"
        ))
        .await
            > 0
    );

    sauvbusard_server::auth::accounts::erase_user(
        &app.state.pool,
        app.state.photos.as_ref(),
        BOB,
        "delete",
    )
    .await
    .expect("erase");
    assert_eq!(
        app.count(&format!(
            "SELECT COUNT(*) FROM content_versions WHERE entity_id = '{OBS_BOB}'"
        ))
        .await,
        0
    );
}

#[tokio::test]
async fn versions_are_append_only_and_leave_only_with_their_content() {
    let app = TestApp::seeded().await;
    let pool = &app.state.pool;
    assert!(
        sqlx::query("UPDATE content_versions SET kind = 'update' WHERE entity_id = ?")
            .bind(OBS_PLAIN)
            .execute(pool)
            .await
            .is_err()
    );
    assert!(
        sqlx::query("UPDATE content_versions SET actor_id = ? WHERE entity_id = ?")
            .bind(BOB)
            .bind(OBS_PLAIN)
            .execute(pool)
            .await
            .is_err()
    );
    assert!(
        sqlx::query("DELETE FROM content_versions WHERE entity_id = ?")
            .bind(OBS_PLAIN)
            .execute(pool)
            .await
            .is_err()
    );
    assert_eq!(
        app.delete(&format!("/observations/{OBS_PLAIN}"), ALICE)
            .await,
        StatusCode::NO_CONTENT
    );
    assert_eq!(
        app.delete(&format!("/trash/observation/{OBS_PLAIN}"), ALICE)
            .await,
        StatusCode::NO_CONTENT
    );
    assert_eq!(
        app.count(&format!(
            "SELECT COUNT(*) FROM content_versions WHERE entity_id = '{OBS_PLAIN}'"
        ))
        .await,
        0
    );
    assert_eq!(
        app.delete(&format!("/nests/{NEST}"), ALICE).await,
        StatusCode::NO_CONTENT
    );
    sauvbusard_server::retention::purge_at(
        pool,
        app.state.photos.as_ref(),
        app.state.clock.now() + chrono::Duration::days(91),
    )
    .await
    .expect("purge");
    for id in [NEST, VISIT, CHICK] {
        assert_eq!(
            app.count(&format!(
                "SELECT COUNT(*) FROM content_versions WHERE entity_id = '{id}'"
            ))
            .await,
            0,
            "{id}"
        );
    }
}

#[tokio::test]
async fn every_versioned_table_snapshots_all_its_columns() {
    let app = TestApp::seeded().await;
    app.insert_photo(&uid(9401), Some(OBS_PLAIN), None, ALICE)
        .await;
    app.insert_video(&uid(9402), OBS_BOB, BOB, 1000, 100).await;
    let (s, v) = app
        .post("/field-days", ALICE, field_day(9403, "2026-06-03", 12))
        .await;
    assert_eq!(s, StatusCode::CREATED, "{v}");
    let not_snapshotted = ["seq", "updated_by", "received_bytes"];
    for (kind, table) in [
        ("observation", "observations"),
        ("nest", "nests"),
        ("nest_visit", "nest_visits"),
        ("nest_chick", "nest_chicks"),
        ("photo", "photos"),
        ("video", "videos"),
        ("field_day", "field_days"),
    ] {
        let mut columns: Vec<String> = sqlx::query_scalar(sqlx::AssertSqlSafe(format!(
            "SELECT name FROM pragma_table_info('{table}')"
        )))
        .fetch_all(&app.state.pool)
        .await
        .expect("columns");
        columns.retain(|c| !not_snapshotted.contains(&c.as_str()));
        columns.sort();
        let mut keys: Vec<String> = sqlx::query_scalar(
            "SELECT j.key FROM content_versions v, json_each(v.snapshot) j WHERE v.entity_type = ? AND v.id = (SELECT MAX(id) FROM content_versions WHERE entity_type = ?)",
        )
        .bind(kind)
        .bind(kind)
        .fetch_all(&app.state.pool)
        .await
        .expect("keys");
        keys.sort();
        assert_eq!(
            keys, columns,
            "{table}: add the new column to the triggers of migration 0022 (or a later one)"
        );
    }
}

#[tokio::test]
async fn migration_0022_starts_every_item_with_an_initial_version() {
    let dir = tempfile::tempdir().expect("tempdir");
    let pool = sauvbusard_server::db::connect(&format!("sqlite://{}/old.db", dir.path().display()))
        .await
        .expect("db");
    sqlx::migrate!("./migrations")
        .run_to(21, &pool)
        .await
        .expect("migrate to 0021");
    for sql in [
        "INSERT INTO users (id, pseudonym, password_hash, role, status, created_at, updated_at, last_seen_at) VALUES ('u1', 'ancien', 'x', 'observer', 'active', '2026-01-01T00:00:00.000Z', '2026-01-01T00:00:00.000Z', '2026-01-01T00:00:00.000Z')",
        "INSERT INTO observations (id, author_id, seq, observed_at, lat, lon, created_at, updated_at, updated_by) VALUES ('o1', 'u1', 1, '2026-05-01T08:00:00.000Z', 48.7, 6.2, '2026-05-01T08:00:00.000Z', '2026-05-02T08:00:00.000Z', 'u1')",
        "INSERT INTO nests (id, author_id, seq, season_year, lat, lon, protection_moves, created_at, updated_at) VALUES ('n1', 'u1', 2, 2026, 48.7, 6.2, '[10]', '2026-05-01T08:00:00.000Z', '2026-05-01T08:00:00.000Z')",
        "INSERT INTO nest_visits (id, nest_id, author_id, seq, visited_at, created_at, updated_at) VALUES ('v1', 'n1', 'u1', 3, '2026-05-03T08:00:00.000Z', '2026-05-03T08:00:00.000Z', '2026-05-03T08:00:00.000Z')",
        "INSERT INTO photos (id, observation_id, author_id, width, height, bytes, created_at) VALUES ('p1', 'o1', 'u1', 10, 10, 100, '2026-05-01T08:00:00.000Z')",
        "INSERT INTO videos (id, observation_id, author_id, status, bytes, received_bytes, sha256, poster_width, poster_height, poster_bytes, created_at, updated_at) VALUES ('vid1', 'o1', 'u1', 'uploading', 10, 0, '0000000000000000000000000000000000000000000000000000000000000000', 1, 1, 1, '2026-05-01T08:00:00.000Z', '2026-05-01T08:00:00.000Z')",
        "INSERT INTO admin_events (id, actor_id, actor_pseudonym, action, target_type, target_id, at) VALUES ('e1', 'u1', 'ancien', 'content_deleted', 'observation', 'o1', '2026-05-04T08:00:00.000Z')",
        "INSERT INTO field_days (id, author_id, seq, day, km, notes, created_at, updated_at) VALUES ('f1', 'u1', 4, '2026-05-05', 42, 'Motif fictif', '2026-05-05T08:00:00.000Z', '2026-05-06T08:00:00.000Z')",
        "INSERT INTO admin_events (id, actor_id, actor_pseudonym, action, target_type, target_id, at) VALUES ('e2', 'u1', 'ancien', 'user_staff_changed', 'user', 'u1', '2026-05-04T08:00:00.000Z')",
        "INSERT INTO admin_events (id, actor_id, actor_pseudonym, action, target_type, target_id, at) VALUES ('e3', 'u1', 'ancien', 'content_updated', 'field_day', 'f1', '2026-05-06T08:00:00.000Z')",
    ] {
        sqlx::query(sqlx::AssertSqlSafe(sql))
            .execute(&pool)
            .await
            .expect(sql);
    }
    sauvbusard_server::db::migrate(&pool)
        .await
        .expect("migrate to latest");
    let rows: Vec<VersionRow> = sqlx::query_as(
        "SELECT entity_type, entity_id, version, kind, actor_id, via, created_at FROM content_versions ORDER BY entity_type, entity_id",
    )
    .fetch_all(&pool)
    .await
    .expect("versions");
    let initial = |t: &str, id: &str, at: &str| {
        (
            t.to_string(),
            id.to_string(),
            1,
            "initial".to_string(),
            None,
            "system".to_string(),
            at.to_string(),
        )
    };
    assert_eq!(
        rows,
        vec![
            initial("field_day", "f1", "2026-05-06T08:00:00.000Z"),
            initial("nest", "n1", "2026-05-01T08:00:00.000Z"),
            initial("nest_visit", "v1", "2026-05-03T08:00:00.000Z"),
            initial("observation", "o1", "2026-05-02T08:00:00.000Z"),
            initial("photo", "p1", "2026-05-01T08:00:00.000Z"),
        ]
    );
    let moves: String = sqlx::query_scalar("SELECT json_extract(snapshot, '$.protection_moves') FROM content_versions WHERE entity_id = 'n1'")
        .fetch_one(&pool)
        .await
        .expect("moves");
    assert_eq!(moves, "[10]");
    assert_eq!(
        sqlx::query_scalar::<_, i64>(
            "SELECT COUNT(*) FROM admin_events WHERE id IN ('e1', 'e2', 'e3')"
        )
        .fetch_one(&pool)
        .await
        .unwrap(),
        3
    );
    for action in [
        "content_reverted",
        "content_bulk_reverted",
        "user_staff_changed",
        "content_updated",
    ] {
        sqlx::query("INSERT INTO admin_events (id, actor_id, actor_pseudonym, action, target_type, target_id, at) VALUES (?, 'u1', 'ancien', ?, 'field_day', 'f1', '2026-05-07T08:00:00.000Z')")
            .bind(format!("x-{action}"))
            .bind(action)
            .execute(&pool)
            .await
            .expect(action);
    }
    sqlx::query("UPDATE observations SET count = 2 WHERE id = 'o1'")
        .execute(&pool)
        .await
        .expect("update");
    let next: (i64, String, Option<String>, String) = sqlx::query_as(
        "SELECT version, kind, actor_id, via FROM content_versions WHERE entity_id = 'o1' ORDER BY version DESC LIMIT 1",
    )
    .fetch_one(&pool)
    .await
    .expect("next");
    assert_eq!(
        next,
        (
            2,
            "update".to_string(),
            Some("u1".to_string()),
            "system".to_string()
        )
    );
    sqlx::query("UPDATE observations SET seq = 9, sector_id = NULL WHERE id = 'o1'")
        .execute(&pool)
        .await
        .expect("technical");
    assert_eq!(
        sqlx::query_scalar::<_, i64>(
            "SELECT COUNT(*) FROM content_versions WHERE entity_id = 'o1'"
        )
        .fetch_one(&pool)
        .await
        .unwrap(),
        2
    );
    let violations: Vec<(String,)> =
        sqlx::query_as("SELECT \"table\" FROM pragma_foreign_key_check")
            .fetch_all(&pool)
            .await
            .expect("fk check");
    assert!(violations.is_empty());
}

#[tokio::test]
async fn field_days_are_versioned_revertable_and_forget_their_notes() {
    let app = TestApp::seeded().await;
    let path = format!("/field-days/{}", uid(9501));
    let (s, v) = app
        .post("/field-days", ALICE, field_day(9501, "2026-06-10", 30))
        .await;
    assert_eq!(s, StatusCode::CREATED, "{v}");
    let mut edited = field_day(9501, "2026-06-10", 55);
    edited["updated_at"] = json!("2026-06-02T08:00:00Z");
    let (s, v) = app.put(&path, ALICE, edited).await;
    assert_eq!(s, StatusCode::OK, "{v}");
    let list = versions(&app, &path, ALICE).await;
    assert_eq!(kinds(&list), ["create", "update"]);
    assert_eq!(list["items"][0]["summary"], "Kilomètres : 30 → 55");
    assert_eq!(list["items"][0]["via"], "app");
    assert_eq!(app.get(&path, BOB).await.0, StatusCode::NOT_FOUND);
    assert_eq!(
        app.get(&format!("{path}/versions"), BOB).await.0,
        StatusCode::FORBIDDEN
    );

    assert_eq!(app.delete(&path, ALICE).await, StatusCode::NO_CONTENT);
    let (s, v) = app
        .post("/field-days", ALICE, field_day(9502, "2026-06-10", 8))
        .await;
    assert_eq!(s, StatusCode::CREATED, "{v}");
    let (s, v) = revert(&app, &path, 1, Some(3), ADMIN, None).await;
    assert_eq!(
        (s, v["code"].clone()),
        (StatusCode::CONFLICT, json!("field_day_exists")),
        "{v}"
    );
    assert_eq!(
        app.delete(&format!("/field-days/{}", uid(9502)), ALICE)
            .await,
        StatusCode::NO_CONTENT
    );
    let (s, v) = revert(&app, &path, 1, Some(3), ADMIN, None).await;
    assert_eq!(s, StatusCode::OK, "{v}");
    let (s, day) = app.get(&path, ALICE).await;
    assert_eq!(s, StatusCode::OK);
    assert_eq!(day["km"], 30);
    let list = versions(&app, &path, ALICE).await;
    assert_eq!(kinds(&list), ["create", "update", "trash", "revert"]);
    assert_eq!(list["items"][0]["actor_id"], ADMIN);

    sauvbusard_server::auth::accounts::erase_user(
        &app.state.pool,
        app.state.photos.as_ref(),
        ALICE,
        "anonymise",
    )
    .await
    .expect("erase");
    assert_eq!(
        app.count(&format!(
            "SELECT COUNT(*) FROM content_versions WHERE entity_type = 'field_day' AND (snapshot LIKE '%Motif fictif%' OR snapshot LIKE '%{ALICE}%')"
        ))
        .await,
        0
    );
    assert!(
        app.count(&format!(
            "SELECT COUNT(*) FROM content_versions WHERE entity_id = '{}'",
            uid(9501)
        ))
        .await
            >= 4
    );
}

#[tokio::test]
async fn token_writes_and_admin_edits_are_attributed_to_their_author() {
    let app = TestApp::seeded().await;
    sqlx::query("UPDATE users SET role = 'data_manager' WHERE id = ?")
        .bind(ALICE)
        .execute(&app.state.pool)
        .await
        .expect("grade");
    let (s, v) = app
        .post(
            "/me/tokens",
            ALICE,
            json!({"name": "assistant MCP", "password": PASSWORD, "scopes": ["read", "write"]}),
        )
        .await;
    assert_eq!(s, StatusCode::CREATED, "{v}");
    let token = v["token"].as_str().expect("token").to_string();
    let id = uid(9601);
    let (s, _, v) = app
        .bearer(
            Method::POST,
            "/observations",
            &token,
            Some(obs(&id, "2026-06-01T08:00:00Z")),
        )
        .await;
    assert_eq!(s, StatusCode::CREATED, "{v}");
    let top = &versions(&app, &format!("/observations/{id}"), ALICE).await["items"][0];
    assert_eq!(
        (top["actor_id"].clone(), top["via"].clone()),
        (json!(ALICE), json!("token"))
    );

    edit(&app, OBS_BOB, ADMIN, |r| r["count"] = json!(9)).await;
    let top = &versions(&app, &format!("/observations/{OBS_BOB}"), BOB).await["items"][0];
    assert_eq!(
        (top["actor_id"].clone(), top["actor_role"].clone()),
        (json!(ADMIN), json!("admin"))
    );
    assert_ne!(top["via"], "system");
    assert_eq!(open_contexts(&app).await, 0);
}

#[tokio::test]
async fn a_revert_cannot_undo_a_moderation_takedown_except_by_an_admin() {
    let app = TestApp::seeded().await;
    app.insert_photo(common::PHOTO_BOB, Some(OBS_BOB), None, BOB)
        .await;
    let (s, _) = app.report_from(COORD, 1, "photo", common::PHOTO_BOB).await;
    assert_eq!(s, StatusCode::CREATED);
    let (s, _) = app.resolve("photo", common::PHOTO_BOB, "trash").await;
    assert_eq!(s, StatusCode::OK);
    let path = format!("/photos/{}", common::PHOTO_BOB);
    let current = versions(&app, &path, ADMIN).await["current_version"]
        .as_i64()
        .unwrap();

    sqlx::query("UPDATE users SET role = 'data_manager', totp_secret = 'secret', totp_enabled_at = '2026-01-01T00:00:00.000Z' WHERE id = ?")
        .bind(ALICE)
        .execute(&app.state.pool)
        .await
        .expect("grade");
    let dm = sauvbusard_server::auth::token::issue_access(
        common::SECRET.as_bytes(),
        ALICE,
        "data_manager",
        true,
        "",
        900,
    )
    .expect("token");
    let (s, v) = revert(&app, &path, 1, Some(current), ALICE, Some(dm)).await;
    assert_eq!(
        (s, v["code"].clone()),
        (StatusCode::FORBIDDEN, json!("forbidden"))
    );
    let trashed = format!(
        "SELECT COUNT(*) FROM photos WHERE id = '{}' AND deleted_at IS NOT NULL",
        common::PHOTO_BOB
    );
    assert_eq!(app.count(&trashed).await, 1);

    let (s, v) = revert(&app, &path, 1, Some(current), ADMIN, None).await;
    assert_eq!(s, StatusCode::OK, "{v}");
    assert_eq!(app.count(&trashed).await, 0);
}
