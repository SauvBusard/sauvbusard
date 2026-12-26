mod common;

use axum::http::{Method, StatusCode};
use common::*;
use serde_json::{Value, json};

#[tokio::test]
async fn sensitive_observation_is_exact_for_every_active_member() {
    let app = TestApp::seeded().await;
    let path = format!("/observations/{OBS_SENSITIVE}");
    for who in [ALICE, BOB, COORD, ADMIN] {
        let (s, v) = app.get(&path, who).await;
        assert_eq!(s, StatusCode::OK);
        assert_eq!(v["location_precision"], "exact");
        assert_eq!(v["sensitive"], true);
        assert_eq!(v["lat"], 48.69012);
        assert_eq!(v["lon"], 6.18234);
        assert_eq!(v["notes"], "Note fictive localisante");
    }

    let (_, plain) = app.get(&format!("/observations/{OBS_PLAIN}"), BOB).await;
    assert_eq!(plain["location_precision"], "exact");
    assert_eq!(plain["sensitive"], false);
    assert_eq!(plain["lat"], 48.70123);
}

#[tokio::test]
async fn coordinator_outside_sector_sees_exact_position() {
    let app = TestApp::seeded().await;
    let id = uid(9500);
    let mut far = obs(&id, "2026-06-01T10:00:00Z");
    far["lat"] = json!(48.17);
    far["lon"] = json!(6.45);
    far["breeding_index"] = json!(8);
    app.post("/observations", BOB, far).await;
    for who in [COORD, ALICE, ADMIN] {
        let (_, v) = app.get(&format!("/observations/{id}"), who).await;
        assert_eq!(v["location_precision"], "exact");
        assert_eq!(
            (v["lat"].as_f64(), v["lon"].as_f64()),
            (Some(48.17), Some(6.45))
        );
    }
}

#[tokio::test]
async fn position_views_are_not_audited_and_audit_lists_exports_only() {
    let app = TestApp::with_args(&["--snapshot-salt", "test-salt-test-salt"]).await;
    app.seed().await;
    let path = format!("/observations/{OBS_SENSITIVE}");
    app.get(&path, COORD).await;
    app.get(&path, BOB).await;
    app.get(&format!("/nests/{NEST}"), ADMIN).await;
    app.get(&format!("/nests/{NEST}"), BOB).await;
    app.get("/nests", BOB).await;
    let (s, v) = app.get("/admin/audit", ADMIN).await;
    assert_eq!(s, StatusCode::OK);
    assert_eq!(v["items"], json!([]));
    let stored: i64 = sqlx::query_scalar("SELECT COUNT(*) FROM access_audit")
        .fetch_one(&app.state.pool)
        .await
        .unwrap();
    assert_eq!(stored, 0);

    sqlx::query("UPDATE users SET role = 'data_manager' WHERE id = ?")
        .bind(BOB)
        .execute(&app.state.pool)
        .await
        .unwrap();
    let (s, _) = app.get("/exports/nests.csv?year=2026", BOB).await;
    assert_eq!(s, StatusCode::OK);
    let (_, v) = app.get("/admin/audit", ADMIN).await;
    let items = v["items"].as_array().unwrap();
    assert_eq!(items.len(), 1);
    assert_eq!(items[0]["actor_pseudonym"], "bob_test");
    assert_eq!(items[0]["entity_type"], "export");
    assert_eq!(items[0]["entity_id"], "exports/nests.csv?year=2026");

    let (s, _) = app.get("/admin/audit", COORD).await;
    assert_eq!(s, StatusCode::FORBIDDEN);
    let (_, filtered) = app
        .get(&format!("/admin/audit?actor_id={BOB}"), ADMIN)
        .await;
    assert_eq!(filtered["items"].as_array().unwrap().len(), 1);
    let (_, by_type) = app.get("/admin/audit?entity_type=export", ADMIN).await;
    assert_eq!(by_type["items"].as_array().unwrap().len(), 1);
    for kind in ["nest", "observation", "photo"] {
        let (s, _) = app
            .get(&format!("/admin/audit?entity_type={kind}"), ADMIN)
            .await;
        assert_eq!(s, StatusCode::UNPROCESSABLE_ENTITY, "{kind}");
    }
    let (s, _) = app
        .get(&format!("/admin/audit?entity_id={NEST}"), ADMIN)
        .await;
    assert_eq!(s, StatusCode::UNPROCESSABLE_ENTITY);
}

#[tokio::test]
async fn nest_is_exact_for_members_but_farmer_contact_stays_private() {
    let app = TestApp::seeded().await;
    let path = format!("/nests/{NEST}");
    let contact = "agriculteur-fictif@example.test 00 00 00 00 00";
    for who in [ALICE, BOB, COORD, ADMIN] {
        let (_, v) = app.get(&path, who).await;
        assert_eq!(v["location_precision"], "exact");
        assert_eq!(v["lat"], 48.69012);
        assert_eq!(v["national_code"], "26CP54395A");
        assert_eq!(v["commune_insee"], "54395");
        assert_eq!(v["lieu_dit"], "Lieu-dit fictif");
        assert_eq!(v["remarks"], "Remarque fictive");
        assert_eq!(v["status"], "located");
        assert_eq!(v["visits"][0]["notes"], "Visite fictive");
        assert_eq!(v["visits"][0]["eggs_seen"], 4);
        let expected = if who == BOB {
            Value::Null
        } else {
            json!(contact)
        };
        assert_eq!(v["farmer_contact"], expected, "{who}");
    }
    let (_, visits) = app.get(&format!("{path}/visits"), BOB).await;
    assert_eq!(visits[0]["notes"], "Visite fictive");
}

#[tokio::test]
async fn farmer_contact_never_reaches_third_parties() {
    let app = TestApp::seeded().await;
    let (_, list) = app.get("/nests", BOB).await;
    assert_eq!(list["items"].as_array().unwrap().len(), 1);
    assert_eq!(list["items"][0]["farmer_contact"], Value::Null);
    assert_eq!(list["items"][0]["location_precision"], "exact");
    assert_eq!(list["items"][0]["lat"], 48.69012);

    let (_, pull) = app.get("/sync/pull", BOB).await;
    assert_eq!(pull["nests"].as_array().unwrap().len(), 0);
    let (_, pull) = app.get("/sync/pull", ALICE).await;
    assert_eq!(
        pull["nests"][0]["farmer_contact"],
        "agriculteur-fictif@example.test 00 00 00 00 00"
    );

    let (s, v) = app
        .put(&format!("/nests/{NEST}"), BOB, {
            let mut n = nest(NEST, "2027-01-01T00:00:00Z");
            n["farmer_contact"] = json!("pirate@example.test");
            n
        })
        .await;
    assert_eq!(
        (s, v["code"].as_str()),
        (StatusCode::FORBIDDEN, Some("forbidden"))
    );
    let all = serde_json::to_string(&app.get("/observations", BOB).await.1).unwrap();
    assert!(!all.contains("agriculteur-fictif"));
    let row: (String,) =
        sqlx::query_as("SELECT contact FROM nest_farmer_contacts WHERE nest_id = ?")
            .bind(NEST)
            .fetch_one(&app.state.pool)
            .await
            .unwrap();
    assert!(row.0.starts_with("agriculteur-fictif"));
}

#[tokio::test]
async fn farmer_contact_write_semantics() {
    let app = TestApp::seeded().await;
    let (_, mut nest_body) = app.get(&format!("/nests/{NEST}"), ALICE).await;
    let obj = nest_body.as_object_mut().unwrap();
    obj.remove("farmer_contact");
    obj.insert("updated_at".into(), json!("2027-01-01T00:00:00Z"));
    obj.insert("remarks".into(), json!("Modifie"));
    let (s, v) = app
        .put(&format!("/nests/{NEST}"), ALICE, nest_body.clone())
        .await;
    assert_eq!(s, StatusCode::OK);
    assert_eq!(
        v["farmer_contact"],
        "agriculteur-fictif@example.test 00 00 00 00 00"
    );
    assert_eq!(v["remarks"], "Modifie");

    nest_body["farmer_contact"] = Value::Null;
    nest_body["updated_at"] = json!("2027-01-02T00:00:00Z");
    let (_, v) = app
        .put(&format!("/nests/{NEST}"), ALICE, nest_body.clone())
        .await;
    assert_eq!(v["farmer_contact"], Value::Null);

    nest_body["farmer_contact"] = json!("autre@example.test");
    nest_body["updated_at"] = json!("2027-01-03T00:00:00Z");
    let (_, v) = app.put(&format!("/nests/{NEST}"), COORD, nest_body).await;
    assert_eq!(v["farmer_contact"], "autre@example.test");
    assert_eq!(v["author_id"], ALICE);
}

#[tokio::test]
async fn me_export_contains_exact_data_and_attachment_header() {
    let app = TestApp::seeded().await;
    let t = app.token(ALICE);
    let (s, h, v) = app
        .send(Method::GET, "/api/v1/me/export", Some(&t), None)
        .await;
    assert_eq!(s, StatusCode::OK);
    assert_eq!(
        h["content-disposition"],
        "attachment; filename=\"sauvbusard-export.json\""
    );
    assert_eq!(v["user"]["pseudonym"], "alice_test");
    assert_eq!(v["user"].get("email"), Some(&serde_json::Value::Null));
    assert_eq!(v["observations"].as_array().unwrap().len(), 3);
    assert_eq!(
        v["nests"][0]["farmer_contact"],
        "agriculteur-fictif@example.test 00 00 00 00 00"
    );
    assert_eq!(v["nests"][0]["lat"], 48.69012);
    assert_eq!(v["nest_visits"].as_array().unwrap().len(), 1);
    assert_eq!(v["nest_chicks"].as_array().unwrap().len(), 1);
    assert_eq!(v["endorsements_received_count"], 1);
    assert_eq!(v["consents"].as_array().unwrap().len(), 1);

    let (_, bob) = app.get("/me/export", BOB).await;
    assert_eq!(bob["votes"].as_array().unwrap().len(), 1);
    assert_eq!(bob["endorsements_given"][0]["user_id"], ALICE);
}

#[tokio::test]
async fn unauthenticated_requests_cannot_read_data() {
    let app = TestApp::seeded().await;
    for p in [
        "/observations",
        "/nests",
        "/sync/pull",
        "/me",
        "/users/x",
        "/sectors",
        "/stats/summary",
        "/exports/nests.csv",
    ] {
        let (s, _, _) = app.anon(Method::GET, p, None).await;
        assert_eq!(s, StatusCode::UNAUTHORIZED, "{p}");
    }
    let (s, v) = app.get("/sectors", BOB).await;
    assert_eq!(s, StatusCode::OK);
    assert_eq!(v["features"].as_array().unwrap().len(), 1);
    assert_eq!(
        v["features"][0]["properties"]["coordinator_pseudonyms"],
        json!(["coord_test"])
    );
}
