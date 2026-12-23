mod common;

use axum::http::{Method, StatusCode};
use common::*;
use serde_json::{Value, json};

async fn batch(app: &TestApp, user: &str, ops: Vec<Value>) -> (StatusCode, Value) {
    app.post("/batch", user, json!({ "operations": ops })).await
}

async fn version(app: &TestApp, path: &str, user: &str) -> String {
    app.get(path, user).await.1["updated_at"]
        .as_str()
        .unwrap()
        .to_string()
}

fn statuses(v: &Value) -> Vec<&str> {
    v["results"]
        .as_array()
        .unwrap()
        .iter()
        .map(|r| r["status"].as_str().unwrap())
        .collect()
}

#[tokio::test]
async fn a_mixed_lot_reports_each_operation_independently() {
    let app = TestApp::seeded().await;
    let current = version(&app, &format!("/observations/{OBS_PLAIN}"), ALICE).await;
    let fresh = uid(8501);
    let missing = uid(8599);
    let (s, v) = batch(
        &app,
        ALICE,
        vec![
            json!({"op": "update", "type": "observation", "id": OBS_PLAIN, "if_match": current, "changes": {"notes": "lot", "count": 3}}),
            json!({"op": "update", "type": "observation", "id": OBS_PLAIN, "if_match": current, "changes": {"notes": "perdu"}}),
            json!({"op": "update", "type": "observation", "id": OBS_BOB, "if_match": "2026-05-16T07:00:00.000Z", "changes": {"notes": "intrus"}}),
            json!({"op": "update", "type": "observation", "id": missing, "if_match": current, "changes": {"notes": "x"}}),
            json!({"op": "update", "type": "observation", "id": OBS_PLAIN, "if_match": current, "changes": {"breeding_index": 99}}),
            json!({"op": "update", "type": "observation", "id": OBS_PLAIN, "if_match": current, "changes": {"author_id": BOB}}),
            json!({"op": "create", "type": "observation", "id": fresh, "changes": obs(&fresh, "2026-06-01T10:00:00Z")}),
            json!({"op": "transition", "type": "nest", "id": NEST, "to_status": "marked", "note": "bagué"}),
            json!({"op": "transition", "type": "nest", "id": NEST, "to_status": "suspected"}),
            json!({"op": "delete", "type": "observation", "id": fresh}),
            json!({"op": "restore", "type": "observation", "id": fresh}),
            json!({"op": "purge", "type": "observation", "id": fresh}),
            json!({"op": "delete", "type": "observation", "id": fresh}),
            json!({"op": "purge", "type": "observation", "id": fresh}),
        ],
    )
    .await;
    assert_eq!(s, StatusCode::OK, "{v}");
    assert_eq!(
        statuses(&v),
        [
            "applied",
            "stale",
            "forbidden",
            "not_found",
            "invalid",
            "invalid",
            "applied",
            "applied",
            "invalid",
            "applied",
            "applied",
            "not_found",
            "applied",
            "applied"
        ]
    );
    let r = &v["results"];
    for (i, row) in r.as_array().unwrap().iter().enumerate() {
        assert_eq!(row["index"], i);
    }
    assert_eq!(r[0]["record"]["notes"], "lot");
    assert_eq!(r[0]["record"]["count"], 3);
    assert_ne!(r[0]["record"]["updated_at"], current);
    assert_eq!(r[1]["record"]["notes"], "lot");
    assert_eq!(r[1]["record"]["updated_at"], r[0]["record"]["updated_at"]);
    for forbidden in [2, 3] {
        assert!(r[forbidden].get("record").is_none());
        assert!(r[forbidden]["error"]["code"].is_string());
    }
    assert_eq!(r[4]["error"]["errors"][0]["field"], "breeding_index");
    assert_eq!(r[5]["error"]["errors"][0]["field"], "changes.author_id");
    assert_eq!(r[6]["record"]["id"], fresh);
    assert_eq!(r[7]["record"]["status"], "marked");
    assert_eq!(r[8]["error"]["code"], "invalid_transition");
    assert!(r[9]["record"]["deleted_at"].is_string());
    assert_eq!(r[10]["record"]["deleted_at"], Value::Null);
    assert!(r[13].get("record").is_none());

    let (_, mine) = app.get(&format!("/observations/{OBS_PLAIN}"), ALICE).await;
    assert_eq!(mine["notes"], "lot");
    let (_, bobs) = app.get(&format!("/observations/{OBS_BOB}"), BOB).await;
    assert_eq!(bobs["notes"], "");
    assert_eq!(
        app.get(&format!("/observations/{fresh}"), ALICE).await.0,
        StatusCode::NOT_FOUND
    );
    assert_eq!(
        app.count(&format!(
            "SELECT COUNT(*) FROM observations WHERE id = '{fresh}'"
        ))
        .await,
        0
    );
    let (_, nest) = app.get(&format!("/nests/{NEST}"), ALICE).await;
    assert_eq!(nest["status"], "marked");
    assert_eq!(
        nest["status_history"].as_array().unwrap().last().unwrap()["note"],
        "bagué"
    );
}

#[tokio::test]
async fn update_merges_partial_changes_for_nests_visits_and_chicks() {
    let app = TestApp::seeded().await;
    let nest_v = version(&app, &format!("/nests/{NEST}"), ALICE).await;
    let (_, detail) = app.get(&format!("/nests/{NEST}"), ALICE).await;
    let visit = detail["visits"][0]["updated_at"]
        .as_str()
        .unwrap()
        .to_string();
    let chick = detail["chicks"][0]["updated_at"]
        .as_str()
        .unwrap()
        .to_string();
    let (_, v) = batch(
        &app,
        ALICE,
        vec![
            json!({"op": "update", "type": "nest", "id": NEST, "if_match": nest_v, "changes": {"eggs_count": 5, "farmer_contact": "nouveau@example.test"}}),
            json!({"op": "update", "type": "nest_visit", "id": "01900000-0000-7000-8000-000000000401", "if_match": visit, "changes": {"eggs_seen": 2}}),
            json!({"op": "update", "type": "nest_chick", "id": "01900000-0000-7000-8000-000000000501", "if_match": chick, "changes": {"weight_g": 140}}),
            json!({"op": "update", "type": "nest", "id": NEST, "if_match": nest_v, "changes": {"eggs_count": 9}}),
        ],
    )
    .await;
    assert_eq!(statuses(&v), ["applied", "applied", "applied", "stale"]);
    let r = &v["results"];
    assert_eq!(r[0]["record"]["eggs_count"], 5);
    assert_eq!(r[0]["record"]["farmer_contact"], "nouveau@example.test");
    assert_eq!(r[0]["record"]["lieu_dit"], "Lieu-dit fictif");
    assert_eq!(r[1]["record"]["eggs_seen"], 2);
    assert_eq!(r[1]["record"]["notes"], "Visite fictive");
    assert_eq!(r[2]["record"]["weight_g"], 140);
    assert_eq!(r[2]["record"]["wing_mm"], 98);
    assert_eq!(r[3]["record"]["eggs_count"], 5);
    let (_, after) = app.get(&format!("/nests/{NEST}"), ALICE).await;
    assert_eq!(after["eggs_count"], 5);
    assert_eq!(after["status"], "located");
}

#[tokio::test]
async fn photos_and_videos_accept_only_delete_restore_and_purge() {
    let app = TestApp::seeded().await;
    app.insert_photo(PHOTO_ALICE, Some(OBS_PLAIN), None, ALICE)
        .await;
    let (_, v) = batch(
        &app,
        ALICE,
        vec![
            json!({"op": "update", "type": "photo", "id": PHOTO_ALICE, "if_match": "2026-05-14T10:00:00.000Z", "changes": {"width": 1}}),
            json!({"op": "create", "type": "photo", "id": uid(8601), "changes": {}}),
            json!({"op": "transition", "type": "photo", "id": PHOTO_ALICE, "to_status": "marked"}),
            json!({"op": "delete", "type": "photo", "id": PHOTO_ALICE}),
            json!({"op": "restore", "type": "photo", "id": PHOTO_ALICE}),
            json!({"op": "delete", "type": "photo", "id": PHOTO_ALICE}),
            json!({"op": "purge", "type": "photo", "id": PHOTO_ALICE}),
            json!({"op": "teleport", "type": "photo", "id": PHOTO_ALICE}),
            json!({"op": "delete", "type": "gizmo", "id": PHOTO_ALICE}),
            json!({"op": "delete", "type": "photo", "id": "not-a-uuid"}),
        ],
    )
    .await;
    assert_eq!(
        statuses(&v),
        [
            "invalid", "invalid", "invalid", "applied", "applied", "applied", "applied", "invalid",
            "invalid", "invalid"
        ]
    );
    assert!(v["results"][3]["record"]["id"] == PHOTO_ALICE);
    assert_eq!(app.count("SELECT COUNT(*) FROM photos").await, 0);

    app.insert_photo(PHOTO_BOB, Some(OBS_BOB), None, BOB).await;
    let (_, v) = batch(
        &app,
        ALICE,
        vec![
            json!({"op": "delete", "type": "photo", "id": PHOTO_BOB}),
            json!({"op": "purge", "type": "photo", "id": PHOTO_BOB}),
        ],
    )
    .await;
    assert_eq!(statuses(&v), ["forbidden", "not_found"]);
    let (_, v) = batch(
        &app,
        ADMIN,
        vec![json!({"op": "delete", "type": "photo", "id": PHOTO_BOB})],
    )
    .await;
    assert_eq!(statuses(&v), ["applied"]);
}

#[tokio::test]
async fn restore_of_moderated_content_stays_an_admin_decision() {
    let app = TestApp::seeded().await;
    for (n, u) in [(1, ALICE), (2, COORD), (3, ADMIN)] {
        assert_eq!(
            app.report_from(u, n, "observation", OBS_BOB).await.0,
            StatusCode::CREATED
        );
    }
    assert_eq!(
        app.resolve("observation", OBS_BOB, "trash").await.0,
        StatusCode::OK
    );
    let (_, v) = batch(
        &app,
        BOB,
        vec![json!({"op": "restore", "type": "observation", "id": OBS_BOB})],
    )
    .await;
    assert_eq!(statuses(&v), ["forbidden"]);
    assert!(v["results"][0].get("record").is_none());
    let (_, v) = batch(
        &app,
        ADMIN,
        vec![json!({"op": "restore", "type": "observation", "id": OBS_BOB})],
    )
    .await;
    assert_eq!(statuses(&v), ["applied"]);
}

#[tokio::test]
async fn request_shape_limits_and_rate() {
    let app = TestApp::seeded().await;
    let op = json!({"op": "delete", "type": "observation", "id": uid(8700)});
    for body in [
        json!({}),
        json!({"operations": []}),
        json!({"operations": "x"}),
        json!({"operations": vec![op.clone(); 201]}),
    ] {
        let (s, v) = app.post("/batch", ALICE, body).await;
        assert_eq!(
            (s, v["code"].as_str()),
            (StatusCode::UNPROCESSABLE_ENTITY, Some("validation"))
        );
    }
    let (s, v) = batch(&app, ALICE, vec![op.clone(); 200]).await;
    assert_eq!(s, StatusCode::OK);
    assert_eq!(v["results"].as_array().unwrap().len(), 200);
    assert_eq!(
        app.send(
            Method::POST,
            "/api/v1/batch",
            None,
            Some(json!({"operations": [op.clone()]}))
        )
        .await
        .0,
        StatusCode::UNAUTHORIZED
    );

    let app = TestApp::seeded().await;
    for i in 0..30 {
        let (s, _) = batch(&app, ALICE, vec![op.clone()]).await;
        assert_eq!(s, StatusCode::OK, "call {i}");
    }
    let t = app.token(ALICE);
    let (s, h, v) = app
        .send(
            Method::POST,
            "/api/v1/batch",
            Some(&t),
            Some(json!({"operations": [op.clone()]})),
        )
        .await;
    assert_eq!(
        (s, v["code"].as_str()),
        (StatusCode::TOO_MANY_REQUESTS, Some("rate_limited"))
    );
    assert!(h.contains_key("retry-after"));
    let (s, _) = batch(&app, BOB, vec![op]).await;
    assert_eq!(s, StatusCode::OK);
}

#[tokio::test]
async fn batch_requires_the_current_rules() {
    let app = TestApp::seeded().await;
    sqlx::query("DELETE FROM terms_acceptances WHERE user_id = ?")
        .bind(ALICE)
        .execute(&app.state.pool)
        .await
        .unwrap();
    let (s, v) = batch(
        &app,
        ALICE,
        vec![json!({"op": "delete", "type": "observation", "id": OBS_PLAIN})],
    )
    .await;
    assert_eq!(
        (s, v["code"].as_str(), v["detail"].as_str()),
        (
            StatusCode::FORBIDDEN,
            Some("forbidden"),
            Some("terms_required")
        )
    );
    assert_eq!(
        app.count("SELECT COUNT(*) FROM observations WHERE deleted_at IS NOT NULL")
            .await,
        0
    );
}

#[tokio::test]
async fn strangers_get_no_record_and_no_contact_from_any_result() {
    let app = TestApp::seeded().await;
    let nest_v = version(&app, &format!("/nests/{NEST}"), ALICE).await;
    let sensitive_v = version(&app, &format!("/observations/{OBS_SENSITIVE}"), ALICE).await;
    let (_, set) = batch(
        &app,
        ALICE,
        vec![json!({"op": "update", "type": "nest", "id": NEST, "if_match": nest_v, "changes": {"farmer_contact": "secret-agri@example.test"}})],
    )
    .await;
    assert_eq!(
        set["results"][0]["record"]["farmer_contact"],
        "secret-agri@example.test"
    );
    let nest_v = version(&app, &format!("/nests/{NEST}"), ALICE).await;
    let (s, v) = batch(
        &app,
        BOB,
        vec![
            json!({"op": "update", "type": "nest", "id": NEST, "if_match": nest_v, "changes": {"remarks": "x"}}),
            json!({"op": "update", "type": "nest", "id": NEST, "if_match": "2000-01-01T00:00:00.000Z", "changes": {"remarks": "x"}}),
            json!({"op": "transition", "type": "nest", "id": NEST, "to_status": "marked"}),
            json!({"op": "delete", "type": "nest", "id": NEST}),
            json!({"op": "create", "type": "nest", "id": NEST, "changes": nest(NEST, "2030-01-01T00:00:00Z")}),
            json!({"op": "update", "type": "observation", "id": OBS_SENSITIVE, "if_match": sensitive_v, "changes": {"notes": "x"}}),
            json!({"op": "update", "type": "observation", "id": OBS_SENSITIVE, "if_match": "2000-01-01T00:00:00.000Z", "changes": {"notes": "x"}}),
            json!({"op": "delete", "type": "observation", "id": OBS_SENSITIVE}),
            json!({"op": "restore", "type": "nest", "id": NEST}),
            json!({"op": "purge", "type": "nest", "id": NEST}),
        ],
    )
    .await;
    assert_eq!(s, StatusCode::OK);
    assert_eq!(
        statuses(&v),
        [
            "forbidden",
            "forbidden",
            "forbidden",
            "forbidden",
            "forbidden",
            "forbidden",
            "forbidden",
            "forbidden",
            "not_found",
            "not_found"
        ]
    );
    let text = v.to_string();
    for leak in [
        "secret-agri",
        "Lieu-dit fictif",
        "Remarque fictive",
        "48.69012",
        "6.18234",
        "record",
        "Note fictive",
    ] {
        assert!(!text.contains(leak), "{leak} leaked in {text}");
    }
}

#[tokio::test]
async fn coordinators_edit_inside_their_sector_only() {
    let app = TestApp::seeded().await;
    let far = uid(8801);
    let mut body = nest(&far, "2026-06-01T10:00:00Z");
    body["lat"] = json!(48.17);
    body["lon"] = json!(6.45);
    body["farmer_contact"] = json!("loin@example.test");
    assert_eq!(app.post("/nests", BOB, body).await.0, StatusCode::CREATED);
    let near = version(&app, &format!("/nests/{NEST}"), COORD).await;
    let far_v = version(&app, &format!("/nests/{far}"), BOB).await;
    let (_, v) = batch(
        &app,
        COORD,
        vec![
            json!({"op": "update", "type": "nest", "id": NEST, "if_match": near, "changes": {"eggs_count": 4}}),
            json!({"op": "update", "type": "nest", "id": far, "if_match": far_v, "changes": {"eggs_count": 4}}),
        ],
    )
    .await;
    assert_eq!(statuses(&v), ["applied", "forbidden"]);
    assert_eq!(v["results"][0]["record"]["location_precision"], "exact");
    assert!(!v.to_string().contains("loin@example.test"));
    let (_, v) = batch(&app, ADMIN, vec![json!({"op": "update", "type": "nest", "id": far, "if_match": far_v, "changes": {"eggs_count": 4}})]).await;
    assert_eq!(statuses(&v), ["applied"]);
    assert_eq!(
        v["results"][0]["record"]["farmer_contact"],
        "loin@example.test"
    );
}

#[tokio::test]
async fn a_stale_result_names_the_last_editor_unless_the_caller_blocked_them() {
    let app = TestApp::seeded().await;
    let path = format!("/nests/{NEST}");
    let old = version(&app, &path, ALICE).await;
    let (_, v) = batch(
        &app,
        COORD,
        vec![json!({"op": "update", "type": "nest", "id": NEST, "if_match": old, "changes": {"remarks": "coord edit"}})],
    )
    .await;
    assert_eq!(statuses(&v), ["applied"]);
    let op = json!({"op": "update", "type": "nest", "id": NEST, "if_match": old, "changes": {"remarks": "mine"}});
    let (_, v) = batch(&app, ALICE, vec![op.clone()]).await;
    assert_eq!(statuses(&v), ["stale"]);
    let r = &v["results"][0];
    assert_eq!(r["error"]["code"], "stale");
    assert_eq!(r["error"]["updated_at"], r["record"]["updated_at"]);
    assert_eq!(r["error"]["updated_by_pseudonym"], "coord_test");
    assert!(r["error"].get("server_record").is_none());

    let (s, _) = app
        .put(&format!("/me/blocks/{COORD}"), ALICE, json!({}))
        .await;
    assert_eq!(s, StatusCode::OK);
    let (_, v) = batch(&app, ALICE, vec![op]).await;
    assert_eq!(
        v["results"][0]["error"]["updated_by_pseudonym"],
        Value::Null
    );
}

#[tokio::test]
async fn an_admin_edits_any_members_content_with_a_two_factor_session_and_it_is_audited() {
    let app = TestApp::seeded().await;
    let visit_id = "01900000-0000-7000-8000-000000000401";
    let chick_id = "01900000-0000-7000-8000-000000000501";
    let obs_v = version(&app, &format!("/observations/{OBS_PLAIN}"), ALICE).await;
    let nest_v = version(&app, &format!("/nests/{NEST}"), ALICE).await;
    let (_, detail) = app.get(&format!("/nests/{NEST}"), ALICE).await;
    let visit = detail["visits"][0]["updated_at"]
        .as_str()
        .unwrap()
        .to_string();
    let chick = detail["chicks"][0]["updated_at"]
        .as_str()
        .unwrap()
        .to_string();
    let ops = vec![
        json!({"op": "update", "type": "observation", "id": OBS_PLAIN, "if_match": obs_v, "changes": {"count": 4}}),
        json!({"op": "update", "type": "nest", "id": NEST, "if_match": nest_v, "changes": {"eggs_count": 6}}),
        json!({"op": "update", "type": "nest_visit", "id": visit_id, "if_match": visit, "changes": {"eggs_seen": 3}}),
        json!({"op": "update", "type": "nest_chick", "id": chick_id, "if_match": chick, "changes": {"weight_g": 150}}),
    ];
    let events = || app.count("SELECT COUNT(*) FROM admin_events WHERE action = 'content_updated'");

    let (s, _, v) = app
        .bearer(
            Method::POST,
            "/batch",
            &app.token_without_mfa(ADMIN),
            Some(json!({ "operations": ops })),
        )
        .await;
    assert_eq!(s, StatusCode::OK, "{v}");
    for r in v["results"].as_array().unwrap() {
        assert_eq!(r["status"], "forbidden", "{v}");
        assert_eq!(r["error"]["code"], "mfa_enrolment_required", "{v}");
    }
    let (_, v) = batch(&app, BOB, ops.clone()).await;
    assert_eq!(statuses(&v), ["forbidden"; 4]);
    assert_eq!(events().await, 0);

    let (_, v) = batch(&app, ADMIN, ops).await;
    assert_eq!(statuses(&v), ["applied"; 4], "{v}");
    let r = &v["results"];
    assert_eq!(r[0]["record"]["count"], 4);
    assert_eq!(r[0]["record"]["author_id"], ALICE);
    assert_eq!(r[1]["record"]["eggs_count"], 6);
    assert_eq!(r[2]["record"]["eggs_seen"], 3);
    assert_eq!(r[3]["record"]["weight_g"], 150);
    assert_eq!(events().await, 4);
    for table in ["observations", "nests", "nest_visits", "nest_chicks"] {
        assert_eq!(
            app.count(&format!(
                "SELECT COUNT(*) FROM {table} WHERE author_id = '{ALICE}' AND updated_by = '{ADMIN}'"
            ))
            .await,
            1,
            "{table}"
        );
    }

    let obs_v = version(&app, &format!("/observations/{OBS_PLAIN}"), ALICE).await;
    let (_, observation) = app.get(&format!("/observations/{OBS_PLAIN}"), ALICE).await;
    let mut body = observation.clone();
    body["notes"] = json!("corrigé par un administrateur");
    let bearer = format!("Bearer {}", app.token(ADMIN));
    let tag = format!("\"{obs_v}\"");
    let (s, _, v) = app
        .send_h(
            Method::PUT,
            &format!("/api/v1/observations/{OBS_PLAIN}"),
            &[
                ("authorization", bearer.as_str()),
                ("if-match", tag.as_str()),
            ],
            Some(body),
        )
        .await;
    assert_eq!(s, StatusCode::OK, "{v}");
    assert_eq!(v["notes"], "corrigé par un administrateur");
    assert_eq!(v["author_id"], ALICE);
    assert_eq!(events().await, 5);
}
