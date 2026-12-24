mod common;

use axum::http::StatusCode;
use common::*;
use sauvbusard_server::domain::reference::{chick_age_days, reputation, round3, wilson};
use serde_json::{Value, json};

#[test]
fn wing_table_age_lookup() {
    assert_eq!(chick_age_days("pygargus", 98), Some(14));
    assert_eq!(chick_age_days("cyaneus", 98), Some(14));
    assert_eq!(chick_age_days("aeruginosus", 98), Some(15));
    assert_eq!(chick_age_days("pygargus", 300), None);
    assert_eq!(chick_age_days("pygargus", 20), None);
    assert_eq!(chick_age_days("pygargus", 36), Some(8));
    assert_eq!(chick_age_days("maillardi", 98), None);
    assert_eq!(chick_age_days("pygargus", 103), Some(14));
}

#[test]
fn wilson_lower_bound() {
    assert_eq!(wilson(0, 0), 0.0);
    assert_eq!(round3(wilson(1, 0)), 0.207);
    assert_eq!(round3(wilson(10, 0)), 0.722);
    assert_eq!(round3(wilson(8, 2)), 0.49);
    assert!(wilson(0, 5) < 0.01);
}

#[test]
fn reputation_levels() {
    assert_eq!(reputation(2, 0, 0).1, "new");
    assert_eq!(reputation(40, 0, 10).1, "gold");
    let (score, level) = reputation(5, 5, 0);
    assert!(score < 40);
    assert_eq!(level, "bronze");
}

#[tokio::test]
async fn chick_age_is_computed_by_server() {
    let app = TestApp::seeded().await;
    let (_, nest_detail) = app.get(&format!("/nests/{NEST}"), ALICE).await;
    assert_eq!(nest_detail["chicks"][0]["age_days"], 14);
    assert_eq!(nest_detail["chicks"][0]["birth_on"], "2026-06-06");

    let id = uid(9601);
    let body = |wing: i64, updated: &str| json!({"id": id, "nest_id": NEST, "created_at": updated, "updated_at": updated, "sex": "male", "wing_mm": wing, "ringed_on": "2026-06-25", "age_days": 99, "birth_on": "1999-01-01"});
    let (s, v) = app
        .post(
            &format!("/nests/{NEST}/chicks"),
            ALICE,
            body(300, "2026-06-25T10:00:00Z"),
        )
        .await;
    assert_eq!(s, StatusCode::CREATED);
    assert_eq!(v["age_days"], Value::Null);
    assert_eq!(v["birth_on"], Value::Null);
    let (s, v) = app
        .put(
            &format!("/nest-chicks/{id}"),
            ALICE,
            body(155, "2026-06-26T10:00:00Z"),
        )
        .await;
    assert_eq!(s, StatusCode::OK);
    assert_eq!(v["age_days"], 20);
    assert_eq!(v["birth_on"], "2026-06-05");

    let (s, v) = app
        .post(
            &format!("/nests/{NEST}/chicks"),
            BOB,
            body(155, "2026-06-27T10:00:00Z"),
        )
        .await;
    assert_eq!(s, StatusCode::FORBIDDEN);
    let _ = v;
}

#[tokio::test]
async fn national_code_is_assigned_once_in_creation_order() {
    let app = TestApp::seeded().await;
    let mut second = nest(&uid(9701), "2026-06-01T10:00:00Z");
    second["commune_insee"] = json!("54395");
    let (s, v) = app.post("/nests", BOB, second.clone()).await;
    assert_eq!(s, StatusCode::CREATED);
    assert_eq!(v["national_code"], "26CP54395B");

    second["commune_insee"] = json!("54001");
    second["updated_at"] = json!("2026-06-02T10:00:00Z");
    let (_, v) = app.put(&format!("/nests/{}", uid(9701)), BOB, second).await;
    assert_eq!(v["national_code"], "26CP54395B");

    let mut unknown = nest(&uid(9702), "2026-06-01T10:00:00Z");
    unknown["species"] = json!("unknown");
    unknown["commune_insee"] = json!("54395");
    let (_, v) = app.post("/nests", BOB, unknown.clone()).await;
    assert_eq!(v["national_code"], Value::Null);
    unknown["species"] = json!("cyaneus");
    unknown["updated_at"] = json!("2026-06-02T10:00:00Z");
    let (_, v) = app
        .put(&format!("/nests/{}", uid(9702)), BOB, unknown)
        .await;
    assert_eq!(v["national_code"], "26CC54395A");

    let mut other_year = nest(&uid(9703), "2026-06-01T10:00:00Z");
    other_year["season_year"] = json!(2025);
    other_year["commune_insee"] = json!("2A004");
    let (_, v) = app.post("/nests", BOB, other_year).await;
    assert_eq!(v["national_code"], "25CP2A004A");
}

#[tokio::test]
async fn nest_status_transitions_follow_the_graph() {
    let app = TestApp::seeded().await;
    let id = uid(9800);
    let (s, v) = app
        .post("/nests", BOB, nest(&id, "2026-06-01T10:00:00Z"))
        .await;
    assert_eq!(
        (s, v["status"].as_str()),
        (StatusCode::CREATED, Some("suspected"))
    );

    let path = format!("/nests/{id}/status");
    let (s, v) = app
        .post(&path, BOB, json!({"to_status": "fledged_cleared"}))
        .await;
    assert_eq!(
        (s, v["code"].as_str()),
        (StatusCode::UNPROCESSABLE_ENTITY, Some("invalid_transition"))
    );
    let (s, v) = app
        .post(&path, BOB, json!({"to_status": "located", "note": "drone"}))
        .await;
    assert_eq!((s, v["status"].as_str()), (StatusCode::OK, Some("located")));
    let (s, _) = app.post(&path, ALICE, json!({"to_status": "marked"})).await;
    assert_eq!(s, StatusCode::FORBIDDEN);
    let (s, _) = app.post(&path, BOB, json!({"to_status": "dodo"})).await;
    assert_eq!(s, StatusCode::UNPROCESSABLE_ENTITY);

    let mut put = nest(&id, "2099-01-01T00:00:00Z");
    put["status"] = json!("failed_protected");
    let (s, v) = app.put(&format!("/nests/{id}"), BOB, put.clone()).await;
    assert_eq!(
        (s, v["code"].as_str()),
        (StatusCode::UNPROCESSABLE_ENTITY, Some("invalid_transition"))
    );
    put["status"] = json!("protected");
    let (s, _) = app.put(&format!("/nests/{id}"), BOB, put).await;
    assert_eq!(s, StatusCode::OK);

    let (_, detail) = app.get(&format!("/nests/{id}"), BOB).await;
    let history: Vec<&str> = detail["status_history"]
        .as_array()
        .unwrap()
        .iter()
        .map(|e| e["to_status"].as_str().unwrap())
        .collect();
    assert_eq!(history, ["suspected", "located", "protected"]);
    assert_eq!(detail["status_history"][1]["note"], "drone");
    assert_eq!(detail["status_history"][1]["actor_pseudonym"], "bob_test");
}

#[tokio::test]
async fn coordinator_and_admin_may_leave_the_graph_in_their_sector() {
    let app = TestApp::seeded().await;
    let path = format!("/nests/{NEST}/status");
    let (s, v) = app
        .post(&path, ALICE, json!({"to_status": "failed_protected"}))
        .await;
    assert_eq!(
        (s, v["code"].as_str()),
        (StatusCode::UNPROCESSABLE_ENTITY, Some("invalid_transition"))
    );
    let (s, v) = app
        .post(&path, COORD, json!({"to_status": "failed_protected"}))
        .await;
    assert_eq!(
        (s, v["status"].as_str()),
        (StatusCode::OK, Some("failed_protected"))
    );
    assert_eq!(v["author_id"], ALICE);
    let (s, v) = app
        .post(&path, ADMIN, json!({"to_status": "suspected"}))
        .await;
    assert_eq!(
        (s, v["status"].as_str()),
        (StatusCode::OK, Some("suspected"))
    );

    let far = uid(9810);
    let mut far_nest = nest(&far, "2026-06-01T10:00:00Z");
    far_nest["lat"] = json!(48.17);
    far_nest["lon"] = json!(6.45);
    app.post("/nests", BOB, far_nest).await;
    let (s, _) = app
        .post(
            &format!("/nests/{far}/status"),
            COORD,
            json!({"to_status": "failed_protected"}),
        )
        .await;
    assert_eq!(s, StatusCode::FORBIDDEN);
}

#[tokio::test]
async fn visits_follow_nest_permissions_and_deleting_a_nest_cascades() {
    let app = TestApp::seeded().await;
    let visit = |id: &str, updated: &str| json!({"id": id, "nest_id": NEST, "created_at": updated, "updated_at": updated, "visited_at": "2026-06-01T09:00:00Z", "eggs_seen": 2});
    let (s, _) = app
        .post(
            &format!("/nests/{NEST}/visits"),
            BOB,
            visit(&uid(9901), "2026-06-01T10:00:00Z"),
        )
        .await;
    assert_eq!(s, StatusCode::FORBIDDEN);
    let (s, v) = app
        .post(
            &format!("/nests/{NEST}/visits"),
            COORD,
            visit(&uid(9902), "2026-06-01T10:00:00Z"),
        )
        .await;
    assert_eq!(
        (s, v["author_id"].as_str()),
        (StatusCode::CREATED, Some(COORD))
    );
    let mut orphan = visit(&uid(9903), "2026-06-01T10:00:00Z");
    orphan["nest_id"] = json!(uid(1));
    let (s, v) = app
        .post(&format!("/nests/{}/visits", uid(1)), ALICE, orphan)
        .await;
    assert_eq!(
        (s, v["errors"][0]["field"].as_str()),
        (StatusCode::UNPROCESSABLE_ENTITY, Some("nest_id"))
    );
    let mut mismatch = visit(&uid(9904), "2026-06-01T10:00:00Z");
    mismatch["nest_id"] = json!(uid(77));
    let (s, v) = app
        .post(&format!("/nests/{NEST}/visits"), ALICE, mismatch)
        .await;
    assert_eq!(
        (s, v["code"].as_str()),
        (StatusCode::UNPROCESSABLE_ENTITY, Some("validation"))
    );
    let (s, v) = app.get(&format!("/nests/{NEST}/visits"), ALICE).await;
    assert_eq!((s, v.as_array().unwrap().len()), (StatusCode::OK, 2));

    assert_eq!(
        app.delete(&format!("/nests/{NEST}"), BOB).await,
        StatusCode::FORBIDDEN
    );
    assert_eq!(
        app.delete(&format!("/nests/{NEST}"), COORD).await,
        StatusCode::NO_CONTENT
    );
    assert_eq!(
        app.delete(&format!("/nests/{NEST}"), COORD).await,
        StatusCode::NO_CONTENT
    );
    let (s, _) = app.get(&format!("/nests/{NEST}"), ALICE).await;
    assert_eq!(s, StatusCode::NOT_FOUND);
    let (_, pull) = app.get("/sync/pull", ALICE).await;
    assert!(
        pull["nest_visits"]
            .as_array()
            .unwrap()
            .iter()
            .all(|v| v["deleted_at"].is_string())
    );
    assert!(
        pull["nest_chicks"]
            .as_array()
            .unwrap()
            .iter()
            .all(|v| v["deleted_at"].is_string())
    );
}

#[tokio::test]
async fn sector_changes_recompute_membership() {
    let app = TestApp::seeded().await;
    let (_, obs_before) = app.get(&format!("/observations/{OBS_BOB}"), BOB).await;
    assert_eq!(obs_before["sector_id"], Value::Null);

    let geometry = json!({"type": "Polygon", "coordinates": [[[6.3, 48.0], [6.6, 48.0], [6.6, 48.3], [6.3, 48.3], [6.3, 48.0]]]});
    let (s, _) = app
        .post(
            "/sectors",
            COORD,
            json!({"name": "Interdit", "geometry": geometry}),
        )
        .await;
    assert_eq!(s, StatusCode::FORBIDDEN);
    let (s, v) = app
        .post(
            "/sectors",
            ADMIN,
            json!({"name": "Secteur fictif Epinal", "geometry": geometry}),
        )
        .await;
    assert_eq!(s, StatusCode::CREATED);
    let new_id = v["id"].as_str().unwrap().to_string();
    let (_, after) = app.get(&format!("/observations/{OBS_BOB}"), BOB).await;
    assert_eq!(after["sector_id"], new_id);
    let (_, pull) = app.get("/sync/pull", BOB).await;
    assert!(
        pull["observations"]
            .as_array()
            .unwrap()
            .iter()
            .all(|o| o["sector_id"] == new_id)
    );

    let (s, _) = app
        .post(
            "/sectors",
            ADMIN,
            json!({"name": "Mauvais", "geometry": {"type": "Point", "coordinates": [1, 2]}}),
        )
        .await;
    assert_eq!(s, StatusCode::UNPROCESSABLE_ENTITY);
    assert_eq!(
        app.delete(&format!("/sectors/{new_id}"), ADMIN).await,
        StatusCode::NO_CONTENT
    );
    let (_, back) = app.get(&format!("/observations/{OBS_BOB}"), BOB).await;
    assert_eq!(back["sector_id"], Value::Null);
}

#[tokio::test]
async fn admin_sets_roles_and_sectors() {
    let app = TestApp::seeded().await;
    let (s, _) = app
        .put(
            &format!("/admin/users/{BOB}/role"),
            ALICE,
            json!({"role": "admin"}),
        )
        .await;
    assert_eq!(s, StatusCode::FORBIDDEN);
    let (s, v) = app
        .put(
            &format!("/admin/users/{BOB}/role"),
            ADMIN,
            json!({"role": "confirmed_observer", "sector_ids": [SECTOR]}),
        )
        .await;
    assert_eq!(
        (s, v["role"].as_str()),
        (StatusCode::OK, Some("confirmed_observer"))
    );
    let (_, me) = app.get("/me", BOB).await;
    assert_eq!(me["coordinator_sector_ids"], json!([SECTOR]));
    let (_, nest_view) = app.get(&format!("/nests/{NEST}"), BOB).await;
    assert_eq!(
        nest_view["farmer_contact"],
        "agriculteur-fictif@example.test 00 00 00 00 00"
    );
    let (s, _) = app
        .put(
            &format!("/admin/users/{BOB}/role"),
            ADMIN,
            json!({"role": "observer"}),
        )
        .await;
    assert_eq!(s, StatusCode::OK);
    let (_, nest_view) = app.get(&format!("/nests/{NEST}"), BOB).await;
    assert_eq!(nest_view["farmer_contact"], Value::Null);
    assert_eq!(nest_view["location_precision"], "exact");
    let (s, _) = app
        .put(
            &format!("/admin/users/{BOB}/role"),
            ADMIN,
            json!({"role": "king"}),
        )
        .await;
    assert_eq!(s, StatusCode::UNPROCESSABLE_ENTITY);
}

#[tokio::test]
async fn sectors_report_their_nests_of_the_current_season() {
    use chrono::Datelike;
    let app = TestApp::seeded().await;
    let season = app.state.clock.now().year();
    let (s, v) = app.get("/sectors", BOB).await;
    assert_eq!(s, StatusCode::OK);
    let features = v["features"].as_array().unwrap();
    assert!(!features.is_empty());
    let mut total = 0;
    for f in features {
        let id = f["id"].as_str().unwrap();
        let expected: i64 = sqlx::query_scalar(
            "SELECT COUNT(*) FROM nests WHERE sector_id = ? AND season_year = ? AND deleted_at IS NULL",
        )
        .bind(id)
        .bind(season)
        .fetch_one(&app.state.pool)
        .await
        .unwrap();
        assert_eq!(f["properties"]["season_year"], season);
        assert_eq!(f["properties"]["season_nest_count"], expected);
        total += expected;
    }
    assert!(total > 0, "the seed has a nest in a sector this season");
}
