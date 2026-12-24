mod common;

use axum::http::StatusCode;
use common::{ADMIN, ALICE, TestApp, nest, obs, uid};
use serde_json::{Value, json};

const ARGS: &[&str] = &["--snapshot-salt", "test-salt-test-salt"];
const STAMP: &str = "2026-06-01T10:00:00.000Z";
const MESSAGE: &str = "Hors du territoire suivi : Meurthe-et-Moselle, Meuse, Vosges";

async fn app() -> TestApp {
    let app = TestApp::with_args(ARGS).await;
    app.seed().await;
    app
}

fn at(mut v: Value, lat: f64, lon: f64) -> Value {
    v["lat"] = json!(lat);
    v["lon"] = json!(lon);
    v
}

const PARIS: (f64, f64) = (48.8566, 2.3522);
const EPINAL: (f64, f64) = (48.17, 6.45);

#[tokio::test]
async fn the_reference_lists_the_default_territory() {
    let app = app().await;
    let (s, v) = app.get("/reference", ALICE).await;
    assert_eq!(s, StatusCode::OK);
    assert_eq!(v["territory"]["departements"], json!(["54", "55", "88"]));
    assert_eq!(
        v["territory"]["label_fr"],
        "Meurthe-et-Moselle, Meuse, Vosges"
    );
    assert!(v["departements"].as_array().unwrap().len() > 90);
}

#[tokio::test]
async fn a_nest_or_observation_outside_the_territory_is_refused() {
    let app = app().await;
    let (s, v) = app
        .post(
            "/nests",
            ALICE,
            at(nest(&uid(7001), STAMP), PARIS.0, PARIS.1),
        )
        .await;
    assert_eq!(s, StatusCode::UNPROCESSABLE_ENTITY, "{v}");
    assert_eq!(v["code"], "outside_territory");
    assert_eq!(v["detail"], MESSAGE);
    let (s, v) = app
        .post(
            "/observations",
            ALICE,
            at(obs(&uid(7002), STAMP), PARIS.0, PARIS.1),
        )
        .await;
    assert_eq!(s, StatusCode::UNPROCESSABLE_ENTITY, "{v}");
    assert_eq!(v["code"], "outside_territory");
    let (s, _) = app
        .post(
            "/nests",
            ALICE,
            at(nest(&uid(7003), STAMP), EPINAL.0, EPINAL.1),
        )
        .await;
    assert_eq!(s, StatusCode::CREATED);
    assert_eq!(
        app.count(
            "SELECT COUNT(*) FROM nests WHERE id IN ('01900000-0000-7000-8000-000000007001')"
        )
        .await,
        0
    );
}

#[tokio::test]
async fn a_refused_item_comes_back_invalid_in_a_sync_batch() {
    let app = app().await;
    let (s, v) = app
        .post(
            "/batch",
            ALICE,
            json!({ "operations": [{
                "op": "create", "type": "observation", "id": uid(7010),
                "changes": at(obs(&uid(7010), STAMP), PARIS.0, PARIS.1),
            }] }),
        )
        .await;
    assert_eq!(s, StatusCode::OK, "{v}");
    assert_eq!(v["results"][0]["status"], "invalid");
    assert_eq!(v["results"][0]["error"]["code"], "outside_territory");
    assert_eq!(v["results"][0]["error"]["detail"], MESSAGE);
}

#[tokio::test]
async fn existing_items_outside_stay_editable_until_their_position_moves_elsewhere() {
    let app = app().await;
    let id = uid(7020);
    let (s, _) = app
        .post(
            "/observations",
            ALICE,
            at(obs(&id, STAMP), EPINAL.0, EPINAL.1),
        )
        .await;
    assert_eq!(s, StatusCode::CREATED);
    let (s, v) = app
        .put(
            "/admin/territory",
            ADMIN,
            json!({ "departements": ["54", "55"] }),
        )
        .await;
    assert_eq!(s, StatusCode::OK, "{v}");
    let mut edit = at(obs(&id, "2026-06-02T10:00:00.000Z"), EPINAL.0, EPINAL.1);
    edit["created_at"] = json!(STAMP);
    edit["notes"] = json!("revu");
    let (s, v) = app.put(&format!("/observations/{id}"), ALICE, edit).await;
    assert_eq!(s, StatusCode::OK, "{v}");
    let (s, v) = app.get(&format!("/observations/{id}"), ALICE).await;
    assert_eq!(s, StatusCode::OK);
    assert_eq!(v["departement_code"], "88");
    let mut moved = at(obs(&id, "2026-06-03T10:00:00.000Z"), PARIS.0, PARIS.1);
    moved["created_at"] = json!(STAMP);
    let (s, v) = app.put(&format!("/observations/{id}"), ALICE, moved).await;
    assert_eq!(s, StatusCode::UNPROCESSABLE_ENTITY, "{v}");
    assert_eq!(
        v["detail"],
        "Hors du territoire suivi : Meurthe-et-Moselle, Meuse"
    );
}

#[tokio::test]
async fn only_an_admin_session_reads_or_changes_the_territory() {
    let app = app().await;
    let (s, _) = app.get("/admin/territory", ALICE).await;
    assert_eq!(s, StatusCode::FORBIDDEN);
    let (s, _) = app
        .put("/admin/territory", ALICE, json!({ "departements": ["54"] }))
        .await;
    assert_eq!(s, StatusCode::FORBIDDEN);
    let (s, v) = app.get("/admin/territory", ADMIN).await;
    assert_eq!(s, StatusCode::OK, "{v}");
    assert_eq!(v["departements"], json!(["54", "55", "88"]));
}

#[tokio::test]
async fn the_territory_needs_at_least_one_known_departement() {
    let app = app().await;
    for body in [
        json!({ "departements": [] }),
        json!({ "departements": ["54", "999"] }),
    ] {
        let (s, v) = app.put("/admin/territory", ADMIN, body).await;
        assert_eq!(s, StatusCode::UNPROCESSABLE_ENTITY, "{v}");
        assert_eq!(v["code"], "validation");
    }
    let (_, v) = app.get("/admin/territory", ADMIN).await;
    assert_eq!(v["departements"], json!(["54", "55", "88"]));
}

#[tokio::test]
async fn the_preview_counts_what_would_fall_outside_and_the_change_is_audited() {
    let app = app().await;
    app.post(
        "/nests",
        ALICE,
        at(nest(&uid(7030), STAMP), EPINAL.0, EPINAL.1),
    )
    .await;
    app.post(
        "/observations",
        ALICE,
        at(obs(&uid(7031), STAMP), EPINAL.0, EPINAL.1),
    )
    .await;
    let (_, before) = app.get("/admin/territory", ADMIN).await;
    assert_eq!(before["outside"], json!({ "nests": 0, "observations": 0 }));
    let (s, preview) = app.get("/admin/territory?departements=54,55", ADMIN).await;
    assert_eq!(s, StatusCode::OK, "{preview}");
    assert!(preview["outside"]["nests"].as_i64().unwrap() >= 1);
    assert!(preview["outside"]["observations"].as_i64().unwrap() >= 1);
    assert_eq!(
        preview["current"]["departements"],
        json!(["54", "55", "88"])
    );
    assert_eq!(
        app.count("SELECT COUNT(*) FROM admin_events WHERE action = 'territory_updated'")
            .await,
        0
    );
    let (s, saved) = app
        .put(
            "/admin/territory",
            ADMIN,
            json!({ "departements": ["55", "54"] }),
        )
        .await;
    assert_eq!(s, StatusCode::OK, "{saved}");
    assert_eq!(saved["departements"], json!(["54", "55"]));
    assert_eq!(saved["label_fr"], "Meurthe-et-Moselle, Meuse");
    let (_, reference) = app.get("/reference", ALICE).await;
    assert_eq!(reference["territory"]["departements"], json!(["54", "55"]));
    assert_eq!(
        app.count("SELECT COUNT(*) FROM admin_events WHERE action = 'territory_updated' AND target_type = 'territory'")
            .await,
        1
    );
    assert!(
        app.count("SELECT COUNT(*) FROM nests WHERE departement_code = '88'")
            .await
            >= 1
    );
}

#[tokio::test]
async fn lists_and_stats_split_inside_and_outside() {
    let app = app().await;
    let id = uid(7040);
    app.post("/nests", ALICE, at(nest(&id, STAMP), EPINAL.0, EPINAL.1))
        .await;
    app.put(
        "/admin/territory",
        ADMIN,
        json!({ "departements": ["54", "55"] }),
    )
    .await;
    let (_, all) = app.get("/nests?limit=200", ADMIN).await;
    let (_, out) = app.get("/nests?territory=out&limit=200", ADMIN).await;
    let (_, inside) = app.get("/nests?territory=in&limit=200", ADMIN).await;
    let n = |v: &Value| v["items"].as_array().unwrap().len();
    assert!(n(&out) >= 1);
    assert_eq!(n(&all), n(&out) + n(&inside));
    assert!(
        out["items"]
            .as_array()
            .unwrap()
            .iter()
            .any(|i| i["id"] == id.as_str())
    );
    let (s, _) = app.get("/nests?territory=nope", ADMIN).await;
    assert_eq!(s, StatusCode::UNPROCESSABLE_ENTITY);
    let total = |v: &Value| v["totals"]["pairs_observed"].as_i64().unwrap();
    let (_, s_in) = app.get("/stats/summary", ADMIN).await;
    let (_, s_all) = app.get("/stats/summary?territory=all", ADMIN).await;
    let (_, s_out) = app.get("/stats/summary?territory=out", ADMIN).await;
    assert_eq!(total(&s_all), total(&s_in) + total(&s_out));
    assert!(total(&s_out) >= 1);
}
