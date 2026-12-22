mod common;

use axum::http::{Method, StatusCode};
use common::*;
use serde_json::{Value, json};

fn blurred(v: &Value) -> bool {
    v["location_precision"] == "blurred"
}

#[tokio::test]
async fn sensitive_observation_is_blurred_for_strangers_and_exact_for_privileged() {
    let app = TestApp::seeded().await;
    let path = format!("/observations/{OBS_SENSITIVE}");

    let (_, as_author) = app.get(&path, ALICE).await;
    assert_eq!(as_author["location_precision"], "exact");
    assert_eq!(as_author["lat"], 48.69012);
    assert_eq!(as_author["notes"], "Note fictive localisante");

    let (_, as_observer) = app.get(&path, BOB).await;
    assert!(blurred(&as_observer));
    assert_eq!(as_observer["sensitive"], true);
    assert_eq!(as_observer["notes"], "");
    assert_ne!(as_observer["lat"], 48.69012);
    assert_ne!(as_observer["lon"], 6.18234);
    let (lat, lon) = (
        as_observer["lat"].as_f64().unwrap(),
        as_observer["lon"].as_f64().unwrap(),
    );
    assert!((lat - 48.69012).abs() < 0.05 && (lon - 6.18234).abs() < 0.05);

    let (_, as_coord) = app.get(&path, COORD).await;
    assert_eq!(as_coord["location_precision"], "exact");
    assert_eq!(as_coord["lat"], 48.69012);
    let (_, as_admin) = app.get(&path, ADMIN).await;
    assert_eq!(as_admin["location_precision"], "exact");

    let (_, plain) = app.get(&format!("/observations/{OBS_PLAIN}"), BOB).await;
    assert_eq!(plain["location_precision"], "exact");
    assert_eq!(plain["sensitive"], false);
    assert_eq!(plain["lat"], 48.70123);
}

#[tokio::test]
async fn coordinator_outside_sector_is_blurred() {
    let app = TestApp::seeded().await;
    let id = uid(9500);
    let mut far = obs(&id, "2026-06-01T10:00:00Z");
    far["lat"] = json!(48.17);
    far["lon"] = json!(6.45);
    far["breeding_index"] = json!(8);
    app.post("/observations", BOB, far).await;
    let (_, v) = app.get(&format!("/observations/{id}"), COORD).await;
    assert!(blurred(&v));
    let (_, v) = app.get(&format!("/observations/{id}"), ADMIN).await;
    assert_eq!(v["location_precision"], "exact");
}

#[tokio::test]
async fn exact_access_by_non_author_is_audited_once_per_day() {
    let app = TestApp::seeded().await;
    let path = format!("/observations/{OBS_SENSITIVE}");
    app.get(&path, COORD).await;
    app.get(&path, COORD).await;
    app.get(&path, ALICE).await;
    app.get(&path, BOB).await;
    app.get(&format!("/nests/{NEST}"), ADMIN).await;
    let (s, v) = app.get("/admin/audit", ADMIN).await;
    assert_eq!(s, StatusCode::OK);
    let items = v["items"].as_array().unwrap();
    assert_eq!(items.len(), 2);
    assert!(items.iter().any(|i| i["actor_pseudonym"] == "coord_test"
        && i["entity_type"] == "observation"
        && i["entity_id"] == OBS_SENSITIVE));
    assert!(
        items
            .iter()
            .any(|i| i["actor_pseudonym"] == "admin_test" && i["entity_type"] == "nest")
    );
    let (s, _) = app.get("/admin/audit", COORD).await;
    assert_eq!(s, StatusCode::FORBIDDEN);
    let (_, filtered) = app
        .get(&format!("/admin/audit?actor_id={COORD}"), ADMIN)
        .await;
    assert_eq!(filtered["items"].as_array().unwrap().len(), 1);
    let (_, by_target) = app
        .get(
            &format!("/admin/audit?entity_type=nest&entity_id={NEST}"),
            ADMIN,
        )
        .await;
    let items = by_target["items"].as_array().unwrap();
    assert_eq!(items.len(), 1);
    assert_eq!(items[0]["entity_id"], NEST);
    let (_, by_type) = app.get("/admin/audit?entity_type=observation", ADMIN).await;
    assert_eq!(by_type["items"].as_array().unwrap().len(), 1);
    let (s, _) = app
        .get(&format!("/admin/audit?entity_id={NEST}"), ADMIN)
        .await;
    assert_eq!(s, StatusCode::UNPROCESSABLE_ENTITY);
    let (s, _) = app.get("/admin/audit?entity_type=photo", ADMIN).await;
    assert_eq!(s, StatusCode::UNPROCESSABLE_ENTITY);
}

#[tokio::test]
async fn nest_is_blurred_and_stripped_for_strangers() {
    let app = TestApp::seeded().await;
    let path = format!("/nests/{NEST}");
    let (_, own) = app.get(&path, ALICE).await;
    assert_eq!(own["location_precision"], "exact");
    assert_eq!(own["national_code"], "26CP54395A");
    assert_eq!(own["commune_insee"], "54395");
    assert_eq!(own["lieu_dit"], "Lieu-dit fictif");
    assert_eq!(own["remarks"], "Remarque fictive");
    assert_eq!(
        own["farmer_contact"],
        "agriculteur-fictif@example.test 00 00 00 00 00"
    );

    let (_, other) = app.get(&path, BOB).await;
    assert!(blurred(&other));
    for k in [
        "commune_insee",
        "lieu_dit",
        "local_code",
        "national_code",
        "remarks",
        "failure_cause",
        "farmer_contact",
    ] {
        assert_eq!(other[k], Value::Null, "{k} leaked");
    }
    assert_ne!(other["lat"], 48.69012);
    assert_eq!(other["status"], "located");
    assert_eq!(other["visits"][0]["notes"], Value::Null);
    assert_eq!(other["visits"][0]["eggs_seen"], 4);

    let (_, coord) = app.get(&path, COORD).await;
    assert_eq!(coord["location_precision"], "exact");
    assert_eq!(
        coord["farmer_contact"],
        "agriculteur-fictif@example.test 00 00 00 00 00"
    );
    assert_eq!(coord["visits"][0]["notes"], "Visite fictive");
    let (_, admin) = app.get(&path, ADMIN).await;
    assert_eq!(
        admin["farmer_contact"],
        "agriculteur-fictif@example.test 00 00 00 00 00"
    );
}

#[tokio::test]
async fn farmer_contact_never_reaches_third_parties() {
    let app = TestApp::seeded().await;
    let (_, list) = app.get("/nests", BOB).await;
    assert_eq!(list["items"].as_array().unwrap().len(), 1);
    assert_eq!(list["items"][0]["farmer_contact"], Value::Null);
    assert!(blurred(&list["items"][0]));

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
    assert!(v["user"].get("email").is_none());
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
