mod common;

use axum::http::{Method, StatusCode};
use chrono::Duration;
use common::{ADMIN, ALICE, BOB, COORD, SECTOR, TestApp, obs, uid};
use sauvbusard_server::domain::time;
use sauvbusard_server::retention;
use serde_json::{Value, json};

const ARGS: &[&str] = &["--snapshot-salt", "test-salt-test-salt"];
const STAMP: &str = "2026-06-01T10:00:00.000Z";

async fn app() -> TestApp {
    let app = TestApp::with_args(ARGS).await;
    app.seed().await;
    app
}

fn day(n: u32, date: &str, km: i64) -> Value {
    json!({
        "id": uid(9000 + n),
        "created_at": STAMP,
        "updated_at": STAMP,
        "day": date,
        "km": km,
        "duration_min": 360,
        "mode": "car",
        "notes": "",
    })
}

fn with(mut v: Value, key: &str, value: Value) -> Value {
    v[key] = value;
    v
}

async fn call(
    app: &TestApp,
    method: Method,
    path: &str,
    token: &str,
    body: Option<Value>,
) -> (StatusCode, axum::http::HeaderMap, Value) {
    app.send(method, &format!("/api/v1{path}"), Some(token), body)
        .await
}

async fn post_day(app: &TestApp, user: &str, body: Value) -> (StatusCode, Value) {
    app.post("/field-days", user, body).await
}

fn ids(v: &Value) -> Vec<String> {
    v["items"]
        .as_array()
        .expect("items")
        .iter()
        .map(|x| x["id"].as_str().expect("id").to_string())
        .collect()
}

async fn csv(app: &TestApp, user: &str, query: &str) -> String {
    let (s, h, bytes) = app
        .send_raw(
            Method::GET,
            &format!("/api/v1/exports/field-days.csv{query}"),
            Some(&app.token(user)),
            None,
        )
        .await;
    assert_eq!(s, StatusCode::OK);
    assert!(
        h["content-disposition"]
            .to_str()
            .expect("header")
            .contains("field-days.csv")
    );
    String::from_utf8(bytes).expect("utf8")
}

#[test]
fn paris_days_follow_daylight_saving_time() {
    let d = |s: &str| time::paris_day(s).expect("day").to_string();
    assert_eq!(d("2026-01-15T23:30:00Z"), "2026-01-16");
    assert_eq!(d("2026-01-15T22:59:00Z"), "2026-01-15");
    assert_eq!(d("2026-07-01T22:30:00Z"), "2026-07-02");
    assert_eq!(d("2026-07-01T21:59:00Z"), "2026-07-01");
    assert_eq!(d("2026-03-29T00:30:00Z"), "2026-03-29");
    assert_eq!(d("2026-03-29T01:00:00Z"), "2026-03-29");
    assert_eq!(d("2026-03-29T22:30:00Z"), "2026-03-30");
    assert_eq!(d("2026-10-25T21:30:00Z"), "2026-10-25");
    assert_eq!(d("2026-10-25T23:30:00Z"), "2026-10-26");
}

#[tokio::test]
async fn a_member_creates_reads_updates_and_deletes_a_day() {
    let app = app().await;
    let a = day(1, "2026-06-10", 80);
    let (s, v) = post_day(&app, ALICE, a.clone()).await;
    assert_eq!(s, StatusCode::CREATED, "{v}");
    assert_eq!(v["author_id"], ALICE);
    assert_eq!(v["author_pseudonym"], "alice_test");
    assert_eq!(v["staff"], false);
    assert_eq!(v["counted_km"], 80);
    assert_eq!(v["updated_by"], ALICE);
    assert_eq!(v["sector_id"], Value::Null);

    let (s, again) = post_day(&app, ALICE, a.clone()).await;
    assert_eq!(s, StatusCode::OK, "{again}");
    assert_eq!(again["id"], a["id"]);

    let t = app.token(ALICE);
    let path = format!("/field-days/{}", a["id"].as_str().unwrap());
    let (s, h, got) = call(&app, Method::GET, &path, &t, None).await;
    assert_eq!(s, StatusCode::OK);
    let etag = h["etag"].to_str().expect("etag").to_string();
    assert_eq!(etag, format!("\"{}\"", got["updated_at"].as_str().unwrap()));

    let changed = with(
        with(a.clone(), "km", json!(95)),
        "notes",
        json!("Mise à jour"),
    );
    let (s, h, put) = app
        .send_h(
            Method::PUT,
            &format!("/api/v1{path}"),
            &[
                ("authorization", &format!("Bearer {t}")),
                ("if-match", &etag),
            ],
            Some(changed),
        )
        .await;
    assert_eq!(s, StatusCode::OK, "{put}");
    assert_eq!(put["km"], 95);
    assert_eq!(put["notes"], "Mise à jour");
    assert_ne!(h["etag"].to_str().unwrap(), etag);

    let (_, list) = app.get("/field-days", ALICE).await;
    assert_eq!(ids(&list), vec![a["id"].as_str().unwrap().to_string()]);
    assert_eq!(list["totals"], json!({"days": 1, "km": 95, "minutes": 360}));

    assert_eq!(app.delete(&path, ALICE).await, StatusCode::NO_CONTENT);
    assert_eq!(app.delete(&path, ALICE).await, StatusCode::NO_CONTENT);
    let (s, _) = app.get(&path, ALICE).await;
    assert_eq!(s, StatusCode::NOT_FOUND);
    let (_, list) = app.get("/field-days", ALICE).await;
    assert!(ids(&list).is_empty());
}

#[tokio::test]
async fn invalid_days_are_rejected() {
    let app = app().await;
    let tomorrow = (time::paris_date(app.state.clock.now()) + Duration::days(1)).to_string();
    let too_far = (time::paris_date(app.state.clock.now()) + Duration::days(2)).to_string();
    let (s, v) = post_day(&app, ALICE, day(1, &tomorrow, 10)).await;
    assert_eq!(s, StatusCode::CREATED, "{v}");
    for (n, body) in [
        (2, day(2, &too_far, 10)),
        (3, day(3, "2026-06-10", 2001)),
        (4, day(4, "2026-06-10", -1)),
        (
            5,
            with(day(5, "2026-06-10", 1), "duration_min", json!(1441)),
        ),
        (6, with(day(6, "2026-06-10", 1), "mode", json!("plane"))),
        (
            7,
            with(day(7, "2026-06-10", 1), "notes", json!("x".repeat(501))),
        ),
        (
            8,
            with(day(8, "2026-06-10", 1), "sector_id", json!(uid(7777))),
        ),
        (9, with(day(9, "2026-13-10", 1), "mode", json!("car"))),
    ] {
        let (s, v) = post_day(&app, ALICE, body).await;
        assert_eq!(s, StatusCode::UNPROCESSABLE_ENTITY, "case {n}: {v}");
    }
    let mut missing = day(10, "2026-06-10", 1);
    missing.as_object_mut().unwrap().remove("mode");
    let (s, _) = post_day(&app, ALICE, missing).await;
    assert_eq!(s, StatusCode::UNPROCESSABLE_ENTITY);
    let (s, v) = post_day(
        &app,
        ALICE,
        with(day(11, "2026-06-10", 0), "duration_min", Value::Null),
    )
    .await;
    assert_eq!(s, StatusCode::CREATED, "{v}");
    assert_eq!(v["duration_min"], Value::Null);
}

#[tokio::test]
async fn one_day_per_member_and_date() {
    let app = app().await;
    let (s, first) = post_day(&app, ALICE, day(1, "2026-06-10", 10)).await;
    assert_eq!(s, StatusCode::CREATED);

    let (s, v) = post_day(&app, ALICE, day(2, "2026-06-10", 20)).await;
    assert_eq!(s, StatusCode::CONFLICT);
    assert_eq!(v["code"], "field_day_exists");
    assert_eq!(v["server_record"]["id"], first["id"]);

    let (s, _) = post_day(&app, BOB, day(3, "2026-06-10", 30)).await;
    assert_eq!(s, StatusCode::CREATED);

    let (s, _) = post_day(&app, ALICE, day(4, "2026-06-11", 20)).await;
    assert_eq!(s, StatusCode::CREATED);
    let moved = with(
        day(4, "2026-06-10", 20),
        "updated_at",
        json!("2026-06-02T10:00:00.000Z"),
    );
    let (s, v) = app
        .put(&format!("/field-days/{}", uid(9004)), ALICE, moved)
        .await;
    assert_eq!(s, StatusCode::CONFLICT, "{v}");
    assert_eq!(v["code"], "field_day_exists");
    assert_eq!(v["server_record"]["id"], first["id"]);

    let (_, push) = app
        .post(
            "/sync/push",
            ALICE,
            json!({"field_days": [day(5, "2026-06-10", 5)]}),
        )
        .await;
    let r = &push["results"][0];
    assert_eq!(r["entity"], "field_day");
    assert_eq!(r["status"], "invalid", "{push}");
    assert_eq!(r["error"]["code"], "field_day_exists");
    assert_eq!(r["error"]["server_record"]["id"], first["id"]);

    let path = format!("/field-days/{}", uid(9001));
    assert_eq!(app.delete(&path, ALICE).await, StatusCode::NO_CONTENT);
    let (s, v) = post_day(&app, ALICE, day(6, "2026-06-10", 40)).await;
    assert_eq!(s, StatusCode::CREATED, "{v}");

    let restore = app
        .post(
            &format!("/trash/field_day/{}/restore", uid(9001)),
            ALICE,
            json!({}),
        )
        .await;
    assert_eq!(restore.0, StatusCode::CONFLICT, "{}", restore.1);
    assert_eq!(restore.1["code"], "field_day_exists");
}

#[tokio::test]
async fn visibility_and_edit_rights_follow_author_sector_and_admin_session() {
    let app = app().await;
    let own = with(day(1, "2026-06-10", 60), "sector_id", json!(SECTOR));
    let outside = day(2, "2026-06-11", 30);
    post_day(&app, ALICE, own.clone()).await;
    post_day(&app, ALICE, outside.clone()).await;
    let in_path = format!("/field-days/{}", uid(9001));
    let out_path = format!("/field-days/{}", uid(9002));

    assert_eq!(app.get(&in_path, BOB).await.0, StatusCode::NOT_FOUND);
    assert_eq!(app.get(&out_path, BOB).await.0, StatusCode::NOT_FOUND);
    assert_eq!(
        app.put(&in_path, BOB, own.clone()).await.0,
        StatusCode::NOT_FOUND
    );
    assert_eq!(app.delete(&in_path, BOB).await, StatusCode::NOT_FOUND);

    assert_eq!(app.get(&in_path, COORD).await.0, StatusCode::OK);
    assert_eq!(app.get(&out_path, COORD).await.0, StatusCode::NOT_FOUND);
    assert_eq!(app.delete(&out_path, COORD).await, StatusCode::NOT_FOUND);

    let t = app.token(COORD);
    let (_, h, current) = call(&app, Method::GET, &in_path, &t, None).await;
    let etag = h["etag"].to_str().unwrap().to_string();
    let edit = with(
        with(own.clone(), "km", json!(61)),
        "notes",
        json!("Corrigé"),
    );
    let (s, h, v) = app
        .send_h(
            Method::PUT,
            &format!("/api/v1{in_path}"),
            &[
                ("authorization", &format!("Bearer {t}")),
                ("if-match", &etag),
            ],
            Some(edit.clone()),
        )
        .await;
    assert_eq!(s, StatusCode::OK, "{v}");
    let etag = h["etag"].to_str().unwrap().to_string();
    assert_eq!(v["author_id"], ALICE);
    assert_eq!(v["updated_by"], COORD);
    assert_eq!(v["staff"], current["staff"]);
    assert_eq!(v["km"], 61);

    let leaving = with(edit, "sector_id", Value::Null);
    let (s, _, v) = app
        .send_h(
            Method::PUT,
            &format!("/api/v1{in_path}"),
            &[
                ("authorization", &format!("Bearer {t}")),
                ("if-match", &etag),
            ],
            Some(leaving),
        )
        .await;
    assert_eq!(s, StatusCode::FORBIDDEN, "{v}");

    let t = app.token_without_mfa(ADMIN);
    let (s, _, v) = call(&app, Method::GET, &out_path, &t, None).await;
    assert_eq!(s, StatusCode::FORBIDDEN);
    assert_eq!(v["code"], "mfa_enrolment_required");
    let (s, _, v) = call(&app, Method::PUT, &out_path, &t, Some(outside.clone())).await;
    assert_eq!(s, StatusCode::FORBIDDEN);
    assert_eq!(v["code"], "mfa_enrolment_required");
    let (s, _, v) = call(&app, Method::DELETE, &out_path, &t, None).await;
    assert_eq!(s, StatusCode::FORBIDDEN);
    assert_eq!(v["code"], "mfa_enrolment_required");
    let (_, _, list) = call(&app, Method::GET, "/field-days", &t, None).await;
    assert!(ids(&list).is_empty());

    let edit = with(
        with(outside.clone(), "km", json!(33)),
        "updated_at",
        json!("2026-07-02T10:00:00.000Z"),
    );
    let (s, v) = app.put(&out_path, ADMIN, edit).await;
    assert_eq!(s, StatusCode::OK, "{v}");
    assert_eq!(v["author_id"], ALICE);
    assert_eq!(v["updated_by"], ADMIN);
    assert_eq!(
        app.count("SELECT COUNT(*) FROM admin_events WHERE action = 'content_updated' AND target_type = 'field_day'").await,
        1
    );
    assert_eq!(
        app.count("SELECT COUNT(*) FROM admin_events WHERE action = 'content_deleted'")
            .await,
        0
    );
    assert_eq!(app.delete(&out_path, ADMIN).await, StatusCode::NO_CONTENT);
    assert_eq!(
        app.count("SELECT COUNT(*) FROM admin_events WHERE action = 'content_deleted' AND target_type = 'field_day'").await,
        1
    );
}

#[tokio::test]
async fn lists_are_scoped_and_totals_skip_passenger_kilometres() {
    let app = app().await;
    post_day(
        &app,
        ALICE,
        with(day(1, "2026-06-10", 50), "sector_id", json!(SECTOR)),
    )
    .await;
    post_day(
        &app,
        ALICE,
        with(day(2, "2026-06-11", 30), "mode", json!("carpool_passenger")),
    )
    .await;
    post_day(&app, ALICE, day(3, "2025-09-01", 10)).await;
    post_day(&app, BOB, day(4, "2026-06-10", 7)).await;
    post_day(&app, COORD, day(5, "2026-06-12", 5)).await;

    let (_, a) = app.get("/field-days", ALICE).await;
    assert_eq!(ids(&a), vec![uid(9002), uid(9001), uid(9003)]);
    assert_eq!(a["totals"], json!({"days": 3, "km": 60, "minutes": 1080}));
    assert_eq!(
        a["seasons"],
        json!([
            {"year": 2026, "days": 2, "km": 50, "minutes": 720},
            {"year": 2025, "days": 1, "km": 10, "minutes": 360}
        ])
    );
    let passenger = a["items"]
        .as_array()
        .unwrap()
        .iter()
        .find(|d| d["id"] == uid(9002))
        .unwrap();
    assert_eq!(passenger["km"], 30);
    assert_eq!(passenger["counted_km"], 0);

    let (_, b) = app.get("/field-days", BOB).await;
    assert_eq!(ids(&b), vec![uid(9004)]);

    let (_, c) = app.get("/field-days", COORD).await;
    assert_eq!(ids(&c), vec![uid(9005), uid(9001)]);
    let (_, c) = app.get("/field-days?mine=true", COORD).await;
    assert_eq!(ids(&c), vec![uid(9005)]);

    let (_, all) = app.get("/field-days", ADMIN).await;
    assert_eq!(ids(&all).len(), 5);
    let (_, y) = app.get("/field-days?year=2025", ADMIN).await;
    assert_eq!(ids(&y), vec![uid(9003)]);
    let (_, s) = app
        .get(&format!("/field-days?sector_id={SECTOR}"), ADMIN)
        .await;
    assert_eq!(ids(&s), vec![uid(9001)]);
    let (_, au) = app
        .get(&format!("/field-days?author_id={BOB}"), ADMIN)
        .await;
    assert_eq!(ids(&au), vec![uid(9004)]);
    let (_, au) = app
        .get(&format!("/field-days?author_id={BOB}"), ALICE)
        .await;
    assert!(ids(&au).is_empty());
    let (s, _) = app.get("/field-days?year=abc", ALICE).await;
    assert_eq!(s, StatusCode::UNPROCESSABLE_ENTITY);

    let admin_no_mfa = app.token_without_mfa(ADMIN);
    let (_, _, list) = call(&app, Method::GET, "/field-days", &admin_no_mfa, None).await;
    assert!(ids(&list).is_empty());
}

#[tokio::test]
async fn stale_writes_return_the_server_record() {
    let app = app().await;
    let a = day(1, "2026-06-10", 10);
    post_day(&app, ALICE, a.clone()).await;
    let path = format!("/field-days/{}", uid(9001));
    let t = app.token(ALICE);
    let (s, _, v) = app
        .send_h(
            Method::PUT,
            &format!("/api/v1{path}"),
            &[
                ("authorization", &format!("Bearer {t}")),
                ("if-match", "\"2020-01-01T00:00:00.000Z\""),
            ],
            Some(with(a.clone(), "km", json!(99))),
        )
        .await;
    assert_eq!(s, StatusCode::PRECONDITION_FAILED, "{v}");
    assert_eq!(v["code"], "stale");
    assert_eq!(v["server_record"]["km"], 10);

    let older = with(
        with(a.clone(), "km", json!(99)),
        "updated_at",
        json!("2026-05-01T10:00:00.000Z"),
    );
    let (s, v) = app.put(&path, ALICE, older).await;
    assert_eq!(s, StatusCode::CONFLICT);
    assert_eq!(v["code"], "stale");
    assert_eq!(v["server_record"]["km"], 10);

    let newer = with(
        with(a, "km", json!(77)),
        "updated_at",
        json!("2026-07-01T10:00:00.000Z"),
    );
    let (s, v) = app.put(&path, ALICE, newer).await;
    assert_eq!(s, StatusCode::OK);
    assert_eq!(v["km"], 77);

    let (s, v) = app
        .put(
            &path,
            ALICE,
            with(day(1, "2026-06-10", 1), "id", json!(uid(1234))),
        )
        .await;
    assert_eq!(s, StatusCode::UNPROCESSABLE_ENTITY, "{v}");
}

#[tokio::test]
async fn the_sector_comes_from_the_first_entry_of_the_paris_day() {
    let app = app().await;
    let (s, v) = post_day(&app, ALICE, day(1, "2026-05-14", 12)).await;
    assert_eq!(s, StatusCode::CREATED);
    assert_eq!(v["sector_id"], SECTOR);
    let (_, v) = post_day(&app, ALICE, day(2, "2026-05-20", 12)).await;
    assert_eq!(v["sector_id"], SECTOR, "nest visit of the day");
    let (_, v) = post_day(&app, ALICE, day(3, "2026-05-21", 12)).await;
    assert_eq!(v["sector_id"], Value::Null);
    let (_, v) = post_day(&app, BOB, day(4, "2026-05-14", 12)).await;
    assert_eq!(
        v["sector_id"],
        Value::Null,
        "other members' entries do not count"
    );

    let late = with(
        obs(&uid(9900), STAMP),
        "observed_at",
        json!("2026-07-01T22:30:00Z"),
    );
    let (s, v) = app.post("/observations", ALICE, late).await;
    assert_eq!(s, StatusCode::CREATED, "{v}");
    let (_, before) = post_day(&app, ALICE, day(5, "2026-07-01", 1)).await;
    assert_eq!(before["sector_id"], Value::Null);
    let (_, after) = post_day(&app, ALICE, day(6, "2026-07-02", 1)).await;
    assert_eq!(
        after["sector_id"], SECTOR,
        "22:30 UTC is already the next day in Paris"
    );

    let explicit = with(day(7, "2026-05-14", 12), "sector_id", Value::Null);
    let (_, v) = post_day(&app, BOB, with(explicit, "id", json!(uid(9008)))).await;
    assert_eq!(v["sector_id"], Value::Null);
}

#[tokio::test]
async fn points_are_the_callers_own_exact_positions_of_the_paris_day() {
    let app = app().await;
    let (s, v) = app.get("/field-days/points?day=2026-05-14", ALICE).await;
    assert_eq!(s, StatusCode::OK, "{v}");
    let list = v.as_array().expect("array");
    assert_eq!(list.len(), 3);
    assert_eq!(list[0]["kind"], "observation");
    assert_eq!(list[0]["id"], common::OBS_SENSITIVE);
    assert_eq!(list[0]["lat"], 48.69012);
    assert_eq!(list[0]["lon"], 6.18234);
    assert_eq!(list[1]["id"], common::OBS_PLAIN);
    assert_eq!(list[2]["id"], "01900000-0000-7000-8000-000000000203");
    assert!(list[0]["at"].as_str() < list[1]["at"].as_str());
    assert!(list[1]["at"].as_str() < list[2]["at"].as_str());

    let (_, v) = app.get("/field-days/points?day=2026-05-20", ALICE).await;
    assert_eq!(v.as_array().unwrap().len(), 1);
    assert_eq!(v[0]["kind"], "nest_visit");
    assert_eq!(v[0]["id"], "01900000-0000-7000-8000-000000000401");
    assert_eq!(v[0]["lat"], 48.69012);

    let (_, v) = app.get("/field-days/points?day=2026-05-14", BOB).await;
    assert!(v.as_array().unwrap().is_empty());
    let (_, v) = app.get("/field-days/points?day=2026-05-15", ALICE).await;
    assert!(v.as_array().unwrap().is_empty());
    let (_, v) = app.get("/field-days/points?day=2026-05-13", ALICE).await;
    assert!(v.as_array().unwrap().is_empty());

    assert_eq!(
        app.delete(&format!("/observations/{}", common::OBS_SENSITIVE), ALICE)
            .await,
        StatusCode::NO_CONTENT
    );
    let (_, v) = app.get("/field-days/points?day=2026-05-14", ALICE).await;
    assert_eq!(v.as_array().unwrap().len(), 2);

    for q in ["", "?day=nope", "?day=2026-02-30"] {
        let (s, _) = app.get(&format!("/field-days/points{q}"), ALICE).await;
        assert_eq!(s, StatusCode::UNPROCESSABLE_ENTITY, "{q}");
    }
}

#[tokio::test]
async fn sync_pulls_own_days_and_pushes_with_last_write_wins() {
    let app = app().await;
    let (_, pull) = app.get("/sync/pull", ALICE).await;
    assert_eq!(pull["field_days"], json!([]));
    let cursor = pull["next_cursor"].as_str().unwrap().to_string();

    let (s, push) = app
        .post(
            "/sync/push",
            ALICE,
            json!({"field_days": [day(1, "2026-06-10", 10)]}),
        )
        .await;
    assert_eq!(s, StatusCode::OK);
    assert_eq!(push["results"][0]["status"], "applied", "{push}");
    assert_eq!(push["results"][0]["server_record"]["km"], 10);

    let newer = with(
        with(
            day(1, "2026-06-10", 15),
            "updated_at",
            json!("2026-07-01T10:00:00.000Z"),
        ),
        "notes",
        json!("à jour"),
    );
    let (_, push) = app
        .post(
            "/sync/push",
            ALICE,
            json!({"field_days": [newer, day(1, "2026-06-10", 1)]}),
        )
        .await;
    assert_eq!(push["results"][0]["status"], "applied");
    assert_eq!(push["results"][1]["status"], "stale");
    assert_eq!(push["results"][1]["server_record"]["km"], 15);

    let (_, push) = app
        .post(
            "/sync/push",
            BOB,
            json!({"field_days": [day(1, "2026-06-10", 1)]}),
        )
        .await;
    assert_eq!(push["results"][0]["status"], "forbidden");

    let (_, pull) = app.get(&format!("/sync/pull?cursor={cursor}"), ALICE).await;
    assert_eq!(pull["field_days"].as_array().unwrap().len(), 1);
    assert_eq!(pull["field_days"][0]["km"], 15);
    let (_, bob) = app.get("/sync/pull", BOB).await;
    assert_eq!(bob["field_days"], json!([]));

    app.delete(&format!("/field-days/{}", uid(9001)), ALICE)
        .await;
    let (_, pull) = app.get(&format!("/sync/pull?cursor={cursor}"), ALICE).await;
    assert!(pull["field_days"][0]["deleted_at"].is_string());

    let revive = with(
        with(
            day(1, "2026-06-10", 15),
            "updated_at",
            json!("2027-01-01T00:00:00.000Z"),
        ),
        "deleted_at",
        Value::Null,
    );
    let (_, push) = app
        .post("/sync/push", ALICE, json!({"field_days": [revive]}))
        .await;
    assert_eq!(push["results"][0]["status"], "applied", "{push}");
    assert!(push["results"][0]["server_record"]["deleted_at"].is_null());
}

#[tokio::test]
async fn trash_lists_restores_and_purges_days() {
    let app = app().await;
    post_day(
        &app,
        ALICE,
        with(day(1, "2026-05-14", 50), "sector_id", json!(SECTOR)),
    )
    .await;
    post_day(&app, ALICE, day(2, "2026-06-11", 20)).await;
    for n in [1, 2] {
        assert_eq!(
            app.delete(&format!("/field-days/{}", uid(9000 + n)), ALICE)
                .await,
            StatusCode::NO_CONTENT
        );
    }

    let (_, mine) = app.get("/me/trash", ALICE).await;
    let item = mine["items"]
        .as_array()
        .unwrap()
        .iter()
        .find(|i| i["id"] == uid(9001))
        .expect("listed");
    assert_eq!(item["type"], "field_day");
    assert_eq!(item["label"], "Journée de terrain du 14/05/2026");
    assert!(item["purge_at"].is_string());
    let (_, admin) = app.get("/admin/trash?type=field_day", ADMIN).await;
    assert_eq!(admin["items"].as_array().unwrap().len(), 2);
    let (_, none) = app.get("/me/trash", BOB).await;
    assert!(none["items"].as_array().unwrap().is_empty());

    let restore = |id: String, user: &'static str| {
        let app = &app;
        async move {
            app.post(&format!("/trash/field_day/{id}/restore"), user, json!({}))
                .await
                .0
        }
    };
    assert_eq!(restore(uid(9001), BOB).await, StatusCode::FORBIDDEN);
    assert_eq!(restore(uid(9002), COORD).await, StatusCode::FORBIDDEN);
    assert_eq!(restore(uid(9001), COORD).await, StatusCode::NO_CONTENT);
    assert_eq!(restore(uid(9002), ALICE).await, StatusCode::NO_CONTENT);
    let (_, list) = app.get("/field-days", ALICE).await;
    assert_eq!(ids(&list).len(), 2);

    let purge = |id: String, user: &'static str| {
        let app = &app;
        async move { app.delete(&format!("/trash/field_day/{id}"), user).await }
    };
    app.delete(&format!("/field-days/{}", uid(9001)), ALICE)
        .await;
    assert_eq!(purge(uid(9001), COORD).await, StatusCode::FORBIDDEN);
    assert_eq!(purge(uid(9001), BOB).await, StatusCode::FORBIDDEN);
    assert_eq!(purge(uid(9002), ALICE).await, StatusCode::NOT_FOUND);
    assert_eq!(purge(uid(9001), ALICE).await, StatusCode::NO_CONTENT);
    assert_eq!(app.count("SELECT COUNT(*) FROM field_days").await, 1);

    app.delete(&format!("/field-days/{}", uid(9002)), ALICE)
        .await;
    assert_eq!(app.delete("/me/trash", ALICE).await, StatusCode::NO_CONTENT);
    assert_eq!(app.count("SELECT COUNT(*) FROM field_days").await, 0);
}

#[tokio::test]
async fn the_daily_purge_erases_days_after_ninety_days() {
    let app = app().await;
    post_day(&app, ALICE, day(1, "2026-06-10", 10)).await;
    post_day(&app, ALICE, day(2, "2026-06-11", 10)).await;
    app.delete(&format!("/field-days/{}", uid(9001)), ALICE)
        .await;
    let soon = app.state.clock.now() + Duration::days(60);
    let report = retention::purge_at(&app.state.pool, app.state.photos.as_ref(), soon)
        .await
        .expect("purge");
    assert_eq!(report.field_days, 0);
    let later = app.state.clock.now() + Duration::days(91);
    let report = retention::purge_at(&app.state.pool, app.state.photos.as_ref(), later)
        .await
        .expect("purge");
    assert_eq!(report.field_days, 1);
    assert_eq!(app.count("SELECT COUNT(*) FROM field_days").await, 1);
}

#[tokio::test]
async fn stats_are_for_coordinators_and_admins_only() {
    let app = app().await;
    post_day(
        &app,
        ALICE,
        with(day(1, "2026-06-10", 100), "sector_id", json!(SECTOR)),
    )
    .await;
    post_day(
        &app,
        ALICE,
        with(
            with(day(2, "2026-06-11", 50), "mode", json!("carpool_passenger")),
            "sector_id",
            json!(SECTOR),
        ),
    )
    .await;
    post_day(
        &app,
        BOB,
        with(day(3, "2026-06-10", 40), "duration_min", json!(90)),
    )
    .await;
    post_day(
        &app,
        COORD,
        with(day(4, "2025-06-10", 20), "sector_id", json!(SECTOR)),
    )
    .await;
    sqlx::query("UPDATE field_days SET staff = 1 WHERE id = ?")
        .bind(uid(9004))
        .execute(&app.state.pool)
        .await
        .unwrap();

    for user in [ALICE, BOB] {
        assert_eq!(
            app.get("/stats/field-days", user).await.0,
            StatusCode::FORBIDDEN
        );
    }
    let t = app.token_without_mfa(ADMIN);
    let (s, _, v) = call(&app, Method::GET, "/stats/field-days", &t, None).await;
    assert_eq!(s, StatusCode::FORBIDDEN);
    assert_eq!(v["code"], "mfa_enrolment_required");

    let (s, v) = app.get("/stats/field-days", ADMIN).await;
    assert_eq!(s, StatusCode::OK, "{v}");
    let rows = v["rows"].as_array().unwrap();
    assert_eq!(rows.len(), 3);
    assert_eq!(rows[0]["year"], 2026);
    assert_eq!(rows[0]["sector_id"], SECTOR);
    assert_eq!(rows[0]["sector_name"], "Secteur fictif Nancy");
    assert_eq!(rows[0]["days"], 2);
    assert_eq!(rows[0]["km"], 100);
    assert_eq!(rows[0]["hours"], 12.0);
    assert_eq!(rows[0]["days_8h"], 1.5);
    assert_eq!(rows[0]["volunteers"], 1);
    assert_eq!(rows[0]["employees"], 0);
    assert_eq!(rows[0]["volunteer_days"], 2);
    assert_eq!(rows[1]["year"], 2026);
    assert_eq!(rows[1]["sector_id"], Value::Null);
    assert_eq!(rows[1]["hours"], 1.5);
    assert_eq!(rows[1]["days_8h"], 0.2);
    assert_eq!(rows[2]["year"], 2025);
    assert_eq!(rows[2]["employees"], 1);
    assert_eq!(rows[2]["employee_days"], 1);
    let totals = &v["totals"];
    assert_eq!(totals["year"], Value::Null);
    assert_eq!(totals["sector_id"], Value::Null);
    assert_eq!(totals["days"], 4);
    assert_eq!(totals["km"], 160);
    assert_eq!(totals["hours"], 19.5);
    assert_eq!(totals["days_8h"], 2.4);
    assert_eq!(totals["volunteers"], 2);
    assert_eq!(totals["employees"], 1);

    let (_, v) = app.get("/stats/field-days", COORD).await;
    assert_eq!(v["rows"].as_array().unwrap().len(), 2);
    assert_eq!(v["totals"]["days"], 3);
    assert_eq!(v["totals"]["km"], 120);
    let (_, v) = app.get("/stats/field-days?year=2025", COORD).await;
    assert_eq!(v["totals"]["days"], 1);
    let (_, v) = app.get("/stats/field-days?year=2026", ADMIN).await;
    assert_eq!(v["totals"]["days"], 3);
    let (_, v) = app
        .get(&format!("/stats/field-days?sector_id={SECTOR}"), ADMIN)
        .await;
    assert_eq!(v["totals"]["days"], 3);

    app.delete(&format!("/field-days/{}", uid(9001)), ALICE)
        .await;
    let (_, v) = app.get("/stats/field-days?year=2026", ADMIN).await;
    assert_eq!(v["totals"]["km"], 40);
}

#[tokio::test]
async fn csv_export_follows_the_list_visibility() {
    let app = app().await;
    post_day(
        &app,
        ALICE,
        with(
            with(day(1, "2026-06-10", 100), "sector_id", json!(SECTOR)),
            "notes",
            json!("=HYPERLINK(1)"),
        ),
    )
    .await;
    post_day(
        &app,
        ALICE,
        with(
            with(day(2, "2026-05-11", 50), "mode", json!("carpool_passenger")),
            "duration_min",
            json!(90),
        ),
    )
    .await;
    post_day(
        &app,
        BOB,
        with(day(3, "2026-06-12", 7), "duration_min", Value::Null),
    )
    .await;

    let text = csv(&app, ALICE, "").await;
    let lines: Vec<&str> = text.lines().collect();
    assert_eq!(
        lines[0],
        "day,pseudonym,status,sector,mode,km,counted_km,hours,notes"
    );
    assert_eq!(lines.len(), 3);
    assert_eq!(
        lines[1],
        "2026-05-11,alice_test,benevole,,carpool_passenger,50,0,1.5,"
    );
    assert_eq!(
        lines[2],
        "2026-06-10,alice_test,benevole,Secteur fictif Nancy,car,100,100,6,'=HYPERLINK(1)"
    );

    let text = csv(&app, BOB, "").await;
    assert!(
        text.lines()
            .nth(1)
            .unwrap()
            .starts_with("2026-06-12,bob_test,benevole,,car,7,7,,")
    );
    assert_eq!(text.lines().count(), 2);

    assert_eq!(csv(&app, COORD, "").await.lines().count(), 2);
    assert_eq!(csv(&app, ADMIN, "").await.lines().count(), 4);
    assert_eq!(
        csv(&app, ADMIN, "?year=2026&mine=true")
            .await
            .lines()
            .count(),
        1
    );
    assert_eq!(
        csv(&app, ADMIN, &format!("?sector_id={SECTOR}"))
            .await
            .lines()
            .count(),
        2
    );

    let (s, _, _) = app
        .send_raw(
            Method::GET,
            "/api/v1/exports/field-days.csv",
            Some(&app.token_without_mfa(ADMIN)),
            None,
        )
        .await;
    assert_eq!(s, StatusCode::OK);
    assert_eq!(
        app.count("SELECT COUNT(*) FROM access_audit WHERE entity_type = 'export' AND entity_id LIKE 'exports/field-days.csv?%'").await,
        6
    );
    let (s, _, _) = app
        .send_raw(Method::GET, "/api/v1/exports/field-days.csv", None, None)
        .await;
    assert_eq!(s, StatusCode::UNAUTHORIZED);
}

#[tokio::test]
async fn home_commune_is_validated_rounded_and_erasable() {
    let app = app().await;
    let (_, me) = app.get("/me", ALICE).await;
    assert_eq!(me["staff"], false);
    assert_eq!(me["home_commune"], Value::Null);

    let t = app.token(ALICE);
    let patch = |body: Value| {
        let (app, t) = (&app, t.clone());
        async move { call(app, Method::PATCH, "/me", &t, Some(body)).await }
    };
    let (s, _, me) = patch(json!({"home_commune": {"insee": "54528", "name": "Toul", "lat": 48.67712, "lon": 5.89251}})).await;
    assert_eq!(s, StatusCode::OK, "{me}");
    assert_eq!(
        me["home_commune"],
        json!({"insee": "54528", "name": "Toul", "lat": 48.677, "lon": 5.893})
    );
    let (_, me) = app.get("/me", ALICE).await;
    assert_eq!(me["home_commune"]["name"], "Toul");

    let (s, _, me) = patch(json!({"locale": "fr"})).await;
    assert_eq!(s, StatusCode::OK);
    assert_eq!(me["home_commune"]["insee"], "54528");

    for bad in [
        json!({"insee": "5452", "name": "Toul", "lat": 48.6, "lon": 5.8}),
        json!({"insee": "54528", "name": "", "lat": 48.6, "lon": 5.8}),
        json!({"insee": "54528", "name": "x".repeat(81), "lat": 48.6, "lon": 5.8}),
        json!({"insee": "54528", "name": "Toul", "lat": 60.0, "lon": 5.8}),
        json!({"insee": "54528", "name": "Toul", "lat": 40.9, "lon": 5.8}),
        json!({"insee": "54528", "name": "Toul", "lat": 48.6, "lon": 10.5}),
        json!({"insee": "54528", "name": "Toul", "lat": 48.6, "lon": -6.1}),
        json!({"insee": "54528", "name": "Toul", "lat": "x", "lon": 5.8}),
        json!("Toul"),
    ] {
        let (s, _, v) = patch(json!({"home_commune": bad.clone()})).await;
        assert_eq!(s, StatusCode::UNPROCESSABLE_ENTITY, "{bad}: {v}");
    }
    let (_, me) = app.get("/me", ALICE).await;
    assert_eq!(me["home_commune"]["insee"], "54528");

    let (s, _, me) = patch(json!({"home_commune": null})).await;
    assert_eq!(s, StatusCode::OK);
    assert_eq!(me["home_commune"], Value::Null);
}

#[tokio::test]
async fn the_member_export_carries_days_status_and_commune() {
    let app = app().await;
    post_day(&app, ALICE, day(1, "2026-06-10", 10)).await;
    post_day(&app, ALICE, day(2, "2026-06-11", 20)).await;
    app.delete(&format!("/field-days/{}", uid(9002)), ALICE)
        .await;
    post_day(&app, BOB, day(3, "2026-06-10", 5)).await;
    let t = app.token(ALICE);
    call(
        &app,
        Method::PATCH,
        "/me",
        &t,
        Some(
            json!({"home_commune": {"insee": "54395", "name": "Nancy", "lat": 48.69, "lon": 6.18}}),
        ),
    )
    .await;
    let (s, _, v) = call(&app, Method::GET, "/me/export", &t, None).await;
    assert_eq!(s, StatusCode::OK);
    assert_eq!(v["field_days"].as_array().unwrap().len(), 2);
    assert_eq!(v["user"]["staff"], false);
    assert_eq!(v["user"]["home_commune"]["insee"], "54395");
}

#[tokio::test]
async fn an_admin_sets_the_status_and_only_new_days_follow_it() {
    let app = app().await;
    let (_, first) = post_day(&app, BOB, day(1, "2026-06-10", 10)).await;
    assert_eq!(first["staff"], false);

    let path = format!("/admin/users/{BOB}/staff");
    let (s, v) = app.put(&path, ADMIN, json!({"staff": true})).await;
    assert_eq!(s, StatusCode::OK, "{v}");
    assert_eq!(v["id"], BOB);
    assert_eq!(v["staff"], true);
    let (_, me) = app.get("/me", BOB).await;
    assert_eq!(me["staff"], true);
    let (_, one) = app.get(&format!("/admin/users/{BOB}"), ADMIN).await;
    assert_eq!(one["staff"], true);
    assert_eq!(
        app.count("SELECT COUNT(*) FROM admin_events WHERE action = 'user_staff_changed'")
            .await,
        1
    );

    let (_, second) = post_day(&app, BOB, day(2, "2026-06-11", 10)).await;
    assert_eq!(second["staff"], true);
    let edit = with(
        with(
            day(1, "2026-06-10", 12),
            "updated_at",
            json!("2026-07-01T10:00:00.000Z"),
        ),
        "km",
        json!(12),
    );
    let (_, edited) = app
        .put(&format!("/field-days/{}", uid(9001)), BOB, edit)
        .await;
    assert_eq!(edited["staff"], false, "existing days keep their status");

    let (_, v) = app.put(&path, ADMIN, json!({"staff": false})).await;
    assert_eq!(v["staff"], false);
    let (_, list) = app.get("/field-days", BOB).await;
    assert_eq!(list["items"][0]["staff"], true);

    assert_eq!(
        app.put(&path, ALICE, json!({"staff": true})).await.0,
        StatusCode::FORBIDDEN
    );
    assert_eq!(
        app.put(&path, COORD, json!({"staff": true})).await.0,
        StatusCode::FORBIDDEN
    );
    let t = app.token_without_mfa(ADMIN);
    let (s, _, v) = call(&app, Method::PUT, &path, &t, Some(json!({"staff": true}))).await;
    assert_eq!(s, StatusCode::FORBIDDEN);
    assert_eq!(v["code"], "mfa_enrolment_required");
    assert_eq!(
        app.put(
            &format!("/admin/users/{}/staff", uid(5555)),
            ADMIN,
            json!({"staff": true})
        )
        .await
        .0,
        StatusCode::NOT_FOUND
    );
    assert_eq!(
        app.put(&path, ADMIN, json!({"staff": "yes"})).await.0,
        StatusCode::UNPROCESSABLE_ENTITY
    );
}

#[tokio::test]
async fn erasing_an_account_deletes_or_anonymises_its_days() {
    let app = app().await;
    let marker = "NOTE_MARQUEUR_PERSONNELLE";
    post_day(
        &app,
        ALICE,
        with(day(1, "2026-06-10", 10), "notes", json!(marker)),
    )
    .await;
    let shared = with(
        with(day(2, "2026-06-10", 20), "notes", json!(marker)),
        "sector_id",
        json!(SECTOR),
    );
    post_day(&app, BOB, shared.clone()).await;
    let edit = with(
        with(shared, "km", json!(21)),
        "updated_at",
        json!("2026-07-01T10:00:00.000Z"),
    );
    let (s, v) = app
        .put(&format!("/field-days/{}", uid(9002)), COORD, edit)
        .await;
    assert_eq!(s, StatusCode::OK, "{v}");
    assert_eq!(
        app.count(&format!(
            "SELECT COUNT(*) FROM field_days WHERE updated_by = '{COORD}'"
        ))
        .await,
        1
    );

    assert_eq!(
        app.delete(&format!("/admin/users/{ALICE}?mode=anonymise"), ADMIN)
            .await,
        StatusCode::NO_CONTENT
    );
    let kept = sqlx::query("SELECT author_id, updated_by, notes, km FROM field_days WHERE id = ?")
        .bind(uid(9001))
        .fetch_one(&app.state.pool)
        .await
        .unwrap();
    use sqlx::Row;
    assert_eq!(kept.get::<Option<String>, _>("author_id"), None);
    assert_eq!(kept.get::<Option<String>, _>("updated_by"), None);
    assert_eq!(kept.get::<String, _>("notes"), "");
    assert_eq!(kept.get::<i64, _>("km"), 10);
    let (_, all) = app.get("/field-days", ADMIN).await;
    assert_eq!(ids(&all).len(), 2);
    let orphan = all["items"]
        .as_array()
        .unwrap()
        .iter()
        .find(|d| d["id"] == uid(9001))
        .unwrap();
    assert_eq!(orphan["author_pseudonym"], Value::Null);
    assert_eq!(all["totals"]["km"], 31);

    assert_eq!(
        app.delete(&format!("/admin/users/{ADMIN}?mode=anonymise"), COORD)
            .await,
        StatusCode::FORBIDDEN
    );
    post_day(
        &app,
        COORD,
        with(day(3, "2026-06-12", 5), "notes", json!(marker)),
    )
    .await;
    assert_eq!(
        app.delete(&format!("/admin/users/{COORD}?mode=delete"), ADMIN)
            .await,
        StatusCode::NO_CONTENT
    );
    assert_eq!(
        app.count(&format!(
            "SELECT COUNT(*) FROM field_days WHERE id = '{}'",
            uid(9003)
        ))
        .await,
        0
    );
    assert_eq!(app.count("SELECT COUNT(*) FROM field_days WHERE updated_by IS NOT NULL AND updated_by NOT IN (SELECT id FROM users)").await, 0);
    assert_eq!(app.count(&format!("SELECT COUNT(*) FROM field_days WHERE id = '{}' AND updated_by IS NULL AND notes = '{marker}'", uid(9002))).await, 1);

    let out = app.dir.path().join("snapshot");
    sauvbusard_server::snapshot::generate(&app.state.pool, &app.state.config, &out)
        .await
        .expect("snapshot");
    for entry in std::fs::read_dir(&out).expect("dir") {
        let path = entry.expect("entry").path();
        assert!(!path.to_string_lossy().contains("field_day"));
        if path.is_file() {
            let bytes = std::fs::read(&path).expect("file");
            assert!(!bytes.windows(marker.len()).any(|w| w == marker.as_bytes()));
        }
    }
    for file in ["observations.csv", "nests.csv"] {
        if let Ok(text) = std::fs::read_to_string(out.join(file)) {
            assert!(!text.contains(marker));
        }
    }
}

#[tokio::test]
async fn purging_an_inactive_account_anonymises_its_days() {
    let app = app().await;
    let marker = "NOTE_MARQUEUR_INACTIF";
    post_day(
        &app,
        BOB,
        with(day(1, "2026-06-10", 10), "notes", json!(marker)),
    )
    .await;
    sqlx::query("UPDATE users SET last_seen_at = '2020-01-01T00:00:00.000Z' WHERE id = ?")
        .bind(BOB)
        .execute(&app.state.pool)
        .await
        .unwrap();
    let report = retention::purge_at(
        &app.state.pool,
        app.state.photos.as_ref(),
        app.state.clock.now(),
    )
    .await
    .expect("purge");
    assert!(report.accounts >= 1);
    assert_eq!(app.count("SELECT COUNT(*) FROM field_days WHERE author_id IS NULL AND notes = '' AND updated_by IS NULL").await, 1);
}

#[tokio::test]
async fn a_pending_deletion_with_the_delete_choice_trashes_the_days() {
    let app = app().await;
    let (id, token) = app.active_user("membre_partant").await;
    let (s, _, v) = call(
        &app,
        Method::POST,
        "/field-days",
        &token,
        Some(day(1, "2026-06-10", 10)),
    )
    .await;
    assert_eq!(s, StatusCode::CREATED, "{v}");
    let (s, _, v) = call(
        &app,
        Method::DELETE,
        "/me",
        &token,
        Some(json!({"password": common::PASSWORD, "observations": "delete"})),
    )
    .await;
    assert_eq!(s, StatusCode::ACCEPTED, "{v}");
    assert_eq!(
        app.count(&format!(
            "SELECT COUNT(*) FROM field_days WHERE author_id = '{id}' AND deleted_at IS NOT NULL"
        ))
        .await,
        1
    );
}

#[tokio::test]
async fn days_require_a_session() {
    let app = app().await;
    for (m, p) in [
        (Method::GET, "/field-days"),
        (Method::POST, "/field-days"),
        (Method::GET, "/field-days/points?day=2026-06-10"),
        (Method::GET, "/stats/field-days"),
    ] {
        let (s, _, _) = app.anon(m, p, Some(json!({}))).await;
        assert_eq!(s, StatusCode::UNAUTHORIZED, "{p}");
    }
}
