mod common;

use axum::http::{Method, StatusCode};
use common::*;
use serde_json::{Value, json};

fn results(v: &Value) -> Vec<(String, String, String)> {
    v["results"]
        .as_array()
        .unwrap()
        .iter()
        .map(|r| {
            (
                r["entity"].as_str().unwrap().into(),
                r["id"].as_str().unwrap().into(),
                r["status"].as_str().unwrap().into(),
            )
        })
        .collect()
}

#[tokio::test]
async fn push_applies_then_goes_stale_then_wins_when_newer() {
    let app = TestApp::seeded().await;
    let id = uid(9001);
    let (s, v) = app
        .post(
            "/sync/push",
            ALICE,
            json!({"observations": [obs(&id, "2026-06-01T10:00:00Z")]}),
        )
        .await;
    assert_eq!(s, StatusCode::OK);
    assert_eq!(results(&v)[0].2, "applied");
    assert_eq!(v["results"][0]["server_record"]["author_id"], ALICE);
    assert_eq!(v["results"][0]["server_record"]["departement_code"], "54");
    assert_eq!(v["results"][0]["server_record"]["region_code"], "44");
    assert_eq!(v["results"][0]["server_record"]["sector_id"], SECTOR);

    let mut same = obs(&id, "2026-06-01T10:00:00Z");
    same["count"] = json!(5);
    let (_, v) = app
        .post("/sync/push", ALICE, json!({"observations": [same]}))
        .await;
    assert_eq!(results(&v)[0].2, "stale");
    assert_eq!(v["results"][0]["server_record"]["count"], 1);

    let mut older = obs(&id, "2026-05-01T10:00:00Z");
    older["count"] = json!(7);
    let (_, v) = app
        .post("/sync/push", ALICE, json!({"observations": [older]}))
        .await;
    assert_eq!(results(&v)[0].2, "stale");

    let mut newer = obs(&id, "2026-06-02T10:00:00Z");
    newer["count"] = json!(3);
    newer["wing_tag_code"] = json!("A1");
    let (_, v) = app
        .post("/sync/push", ALICE, json!({"observations": [newer]}))
        .await;
    assert_eq!(results(&v)[0].2, "applied");
    assert_eq!(v["results"][0]["server_record"]["count"], 3);
    assert_eq!(
        v["results"][0]["server_record"]["wing_tag_code"],
        Value::Null
    );
}

#[tokio::test]
async fn push_reports_forbidden_and_invalid_per_record() {
    let app = TestApp::seeded().await;
    let mut bad = obs(&uid(9002), "2026-06-01T10:00:00Z");
    bad["species"] = json!("dodo");
    bad["count"] = json!(0);
    let mut missing = obs(&uid(9003), "2026-06-01T10:00:00Z");
    missing.as_object_mut().unwrap().remove("lat");
    let hijack = obs(OBS_PLAIN, "2027-01-01T10:00:00Z");
    let (s, v) = app
        .post("/sync/push", BOB, json!({"observations": [bad, missing, hijack, obs(&uid(9004), "2026-06-01T10:00:00Z")]}))
        .await;
    assert_eq!(s, StatusCode::OK);
    let r = results(&v);
    assert_eq!(r[0].2, "invalid");
    assert_eq!(r[1].2, "invalid");
    assert_eq!(r[2].2, "forbidden");
    assert_eq!(r[3].2, "applied");
    let fields: Vec<&str> = v["results"][0]["error"]["errors"]
        .as_array()
        .unwrap()
        .iter()
        .map(|e| e["field"].as_str().unwrap())
        .collect();
    assert!(fields.contains(&"species") && fields.contains(&"count"));
    assert_eq!(v["results"][0]["error"]["code"], "validation");
    assert_eq!(v["results"][1]["error"]["errors"][0]["field"], "lat");
    assert_eq!(v["results"][2]["error"]["code"], "forbidden");

    let (_, one) = app.get(&format!("/observations/{OBS_PLAIN}"), ALICE).await;
    assert_eq!(one["author_id"], ALICE);
}

#[tokio::test]
async fn push_orders_parents_before_children_and_limits_batch() {
    let app = TestApp::seeded().await;
    let nest_id = uid(9100);
    let visit = json!({
        "id": uid(9101), "created_at": "2026-06-01T10:00:00Z", "updated_at": "2026-06-01T10:00:00Z",
        "nest_id": nest_id, "visited_at": "2026-06-01T09:00:00Z", "eggs_seen": 3
    });
    let (_, v) = app
        .post(
            "/sync/push",
            BOB,
            json!({"nest_visits": [visit], "nests": [nest(&nest_id, "2026-06-01T10:00:00Z")]}),
        )
        .await;
    let r = results(&v);
    assert_eq!((r[0].0.as_str(), r[0].2.as_str()), ("nest", "applied"));
    assert_eq!(
        (r[1].0.as_str(), r[1].2.as_str()),
        ("nest_visit", "applied")
    );

    let many: Vec<Value> = (0..201)
        .map(|i| obs(&uid(20000 + i), "2026-06-01T10:00:00Z"))
        .collect();
    let t = app.token(BOB);
    let (s, _, v) = app
        .send(
            Method::POST,
            "/api/v1/sync/push",
            Some(&t),
            Some(json!({"observations": many})),
        )
        .await;
    assert_eq!(
        (s, v["code"].as_str()),
        (StatusCode::PAYLOAD_TOO_LARGE, Some("payload_too_large"))
    );
}

#[tokio::test]
async fn push_clamps_future_updated_at_and_rejects_future_observation() {
    let app = TestApp::seeded().await;
    let id = uid(9200);
    let (_, v) = app
        .post(
            "/sync/push",
            ALICE,
            json!({"observations": [obs(&id, "2099-01-01T00:00:00Z")]}),
        )
        .await;
    assert_eq!(results(&v)[0].2, "applied");
    let stored = v["results"][0]["server_record"]["updated_at"]
        .as_str()
        .unwrap();
    assert!(
        stored < "2099-01-01",
        "updated_at should be clamped to server time, got {stored}"
    );

    let mut future = obs(&uid(9201), "2026-06-01T10:00:00Z");
    future["observed_at"] = json!("2099-01-01T00:00:00Z");
    let (_, v) = app
        .post("/sync/push", ALICE, json!({"observations": [future]}))
        .await;
    assert_eq!(results(&v)[0].2, "invalid");
}

#[tokio::test]
async fn pull_pages_with_cursor_and_includes_deleted() {
    let app = TestApp::seeded().await;
    let (s, first) = app.get("/sync/pull?limit=3", ALICE).await;
    assert_eq!(s, StatusCode::OK);
    let count = |v: &Value| {
        ["observations", "nests", "nest_visits", "nest_chicks"]
            .iter()
            .map(|k| v[k].as_array().unwrap().len())
            .sum::<usize>()
    };
    assert_eq!(count(&first), 3);
    assert_eq!(first["has_more"], true);
    let c1 = first["next_cursor"].as_str().unwrap().to_string();

    let (_, second) = app
        .get(&format!("/sync/pull?limit=500&cursor={c1}"), ALICE)
        .await;
    assert_eq!(count(&second), 3);
    assert_eq!(second["has_more"], false);
    let c2 = second["next_cursor"].as_str().unwrap().to_string();

    let (_, empty) = app.get(&format!("/sync/pull?cursor={c2}"), ALICE).await;
    assert_eq!(count(&empty), 0);
    assert_eq!(empty["next_cursor"], c2);

    assert_eq!(
        app.delete(&format!("/observations/{OBS_PLAIN}"), ALICE)
            .await,
        StatusCode::NO_CONTENT
    );
    let (_, after) = app.get(&format!("/sync/pull?cursor={c2}"), ALICE).await;
    assert_eq!(after["observations"][0]["id"], OBS_PLAIN);
    assert!(after["observations"][0]["deleted_at"].is_string());

    let (_, bob) = app.get("/sync/pull", BOB).await;
    assert_eq!(bob["observations"].as_array().unwrap().len(), 3);
    assert_eq!(bob["nests"].as_array().unwrap().len(), 0);
}

#[tokio::test]
async fn pull_with_purged_cursor_is_gone() {
    let app = TestApp::seeded().await;
    let (_, first) = app.get("/sync/pull?limit=2", ALICE).await;
    let cursor = first["next_cursor"].as_str().unwrap().to_string();
    sqlx::query("UPDATE sync_purge SET purged_through_seq = 100000 WHERE id = 1")
        .execute(&app.state.pool)
        .await
        .unwrap();
    let t = app.token(ALICE);
    let (s, h, v) = app
        .send(
            Method::GET,
            &format!("/api/v1/sync/pull?cursor={cursor}"),
            Some(&t),
            None,
        )
        .await;
    assert_eq!(
        (s, v["code"].as_str()),
        (StatusCode::GONE, Some("cursor_expired"))
    );
    assert_eq!(h["content-type"], "application/problem+json");
    let (s, full) = app.get("/sync/pull", ALICE).await;
    assert_eq!(s, StatusCode::OK);
    assert_eq!(full["observations"].as_array().unwrap().len(), 3);
    let (s, _) = app.get("/sync/pull?cursor=%21%21", ALICE).await;
    assert_eq!(s, StatusCode::UNPROCESSABLE_ENTITY);
}

#[tokio::test]
async fn rest_put_is_last_write_wins() {
    let app = TestApp::seeded().await;
    let id = uid(9300);
    let (s, _) = app
        .post("/observations", ALICE, obs(&id, "2026-06-01T10:00:00Z"))
        .await;
    assert_eq!(s, StatusCode::CREATED);
    let mut stale = obs(&id, "2026-06-01T10:00:00Z");
    stale["count"] = json!(9);
    let (s, v) = app.put(&format!("/observations/{id}"), ALICE, stale).await;
    assert_eq!(
        (s, v["code"].as_str()),
        (StatusCode::CONFLICT, Some("stale"))
    );
    assert_eq!(v["server_record"]["count"], 1);
    let mut fresh = obs(&id, "2026-06-03T10:00:00Z");
    fresh["count"] = json!(9);
    let (s, v) = app.put(&format!("/observations/{id}"), ALICE, fresh).await;
    assert_eq!((s, v["count"].as_i64()), (StatusCode::OK, Some(9)));
    let (s, _) = app
        .put(
            &format!("/observations/{id}"),
            BOB,
            obs(&id, "2026-07-01T10:00:00Z"),
        )
        .await;
    assert_eq!(s, StatusCode::FORBIDDEN);
    let (s, _) = app
        .put(
            &format!("/observations/{}", uid(9999)),
            ALICE,
            obs(&uid(9999), "2026-07-01T10:00:00Z"),
        )
        .await;
    assert_eq!(s, StatusCode::NOT_FOUND);
}

#[tokio::test]
async fn observation_list_filters_and_paginates() {
    let app = TestApp::seeded().await;
    let (s, all) = app.get("/observations?limit=4", BOB).await;
    assert_eq!(s, StatusCode::OK);
    assert_eq!(all["items"].as_array().unwrap().len(), 4);
    let cursor = all["next_cursor"].as_str().unwrap().to_string();
    let (_, rest) = app
        .get(&format!("/observations?limit=4&cursor={cursor}"), BOB)
        .await;
    assert_eq!(rest["items"].as_array().unwrap().len(), 2);
    assert_eq!(rest["next_cursor"], Value::Null);

    let (_, mine) = app.get("/observations?mine=true", BOB).await;
    assert_eq!(mine["items"].as_array().unwrap().len(), 3);
    let (_, sp) = app
        .get(
            "/observations?species=aeruginosus,cyaneus&breeding_min=2",
            BOB,
        )
        .await;
    assert_eq!(sp["items"].as_array().unwrap().len(), 1);
    let (_, bb) = app.get("/observations?bbox=6.4,48.1,6.5,48.2", BOB).await;
    assert_eq!(bb["items"].as_array().unwrap().len(), 3);
    let (_, day) = app
        .get("/observations?from=2026-05-16&to=2026-05-16", BOB)
        .await;
    assert_eq!(day["items"].as_array().unwrap().len(), 3);
    let (s, _) = app.get("/observations?species=dodo", BOB).await;
    assert_eq!(s, StatusCode::UNPROCESSABLE_ENTITY);
    let (s, _) = app.get("/observations?limit=0", BOB).await;
    assert_eq!(s, StatusCode::UNPROCESSABLE_ENTITY);
}

#[tokio::test]
async fn possible_duplicates_on_detail() {
    let app = TestApp::seeded().await;
    let id = uid(9400);
    let mut o = obs(&id, "2026-06-01T10:00:00Z");
    o["observed_at"] = json!("2026-05-14T10:00:00+02:00");
    let (s, _) = app.post("/observations", BOB, o).await;
    assert_eq!(s, StatusCode::CREATED);
    let (_, v) = app.get(&format!("/observations/{id}"), BOB).await;
    assert_eq!(v["possible_duplicate_ids"], json!([]));
    let (_, v) = app.get(&format!("/observations/{id}"), ADMIN).await;
    assert_eq!(v["possible_duplicate_ids"], json!([OBS_SENSITIVE]));
    let (_, list) = app.get("/observations?limit=1", BOB).await;
    assert!(list["items"][0].get("possible_duplicate_ids").is_none());
}
