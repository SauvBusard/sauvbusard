mod common;

use axum::http::StatusCode;
use common::*;
use sauvbusard_server::geo::blur;
use serde_json::json;

const EXACT: (f64, f64) = (48.3301, 6.7101);

async fn present(app: &TestApp, kind: &str, id: &str, user: &str, bbox: [f64; 4]) -> bool {
    let path = format!(
        "/{kind}?bbox={},{},{},{}&limit=500&view=summary",
        bbox[0], bbox[1], bbox[2], bbox[3]
    );
    let (s, v) = app.get(&path, user).await;
    assert_eq!(s, StatusCode::OK, "{path}: {v}");
    v["items"]
        .as_array()
        .expect("items")
        .iter()
        .any(|i| i["id"] == id)
}

async fn bisect(app: &TestApp, kind: &str, id: &str, user: &str) -> (f64, f64) {
    let (mut lo, mut hi) = (40.0, 55.0);
    for _ in 0..40 {
        let mid = (lo + hi) / 2.0;
        if present(app, kind, id, user, [-10.0, mid, 20.0, 60.0]).await {
            lo = mid;
        } else {
            hi = mid;
        }
    }
    let lat = lo;
    let (mut lo, mut hi) = (-10.0, 20.0);
    for _ in 0..40 {
        let mid = (lo + hi) / 2.0;
        if present(app, kind, id, user, [mid, 40.0, 30.0, 60.0]).await {
            lo = mid;
        } else {
            hi = mid;
        }
    }
    (lat, lo)
}

async fn alice_items(app: &TestApp) -> (String, String) {
    let nest_id = uid(7001);
    let mut n = nest(&nest_id, "2026-06-01T10:00:00Z");
    n["lat"] = json!(EXACT.0);
    n["lon"] = json!(EXACT.1);
    let (s, v) = app.post("/nests", ALICE, n).await;
    assert_eq!(s, StatusCode::CREATED, "{v}");
    let obs_id = uid(7002);
    let mut o = obs(&obs_id, "2026-06-01T10:00:00Z");
    o["lat"] = json!(EXACT.0);
    o["lon"] = json!(EXACT.1);
    o["breeding_index"] = json!(5);
    let (s, v) = app.post("/observations", ALICE, o).await;
    assert_eq!(s, StatusCode::CREATED, "{v}");
    (nest_id, obs_id)
}

#[tokio::test]
async fn bbox_bisection_yields_only_the_blur_cell() {
    let app = TestApp::seeded().await;
    let (nest_id, obs_id) = alice_items(&app).await;
    let cell = blur(EXACT.0, EXACT.1, 5000.0);
    assert!((cell.0 - EXACT.0).abs() > 0.005 && (cell.1 - EXACT.1).abs() > 0.005);
    for (kind, id) in [("nests", &nest_id), ("observations", &obs_id)] {
        let (lat, lon) = bisect(&app, kind, id, BOB).await;
        assert!(
            (lat - cell.0).abs() < 1e-6,
            "{kind}: lat {lat} vs cell {}",
            cell.0
        );
        assert!(
            (lon - cell.1).abs() < 1e-6,
            "{kind}: lon {lon} vs cell {}",
            cell.1
        );
        let (lat, lon) = bisect(&app, kind, id, ALICE).await;
        assert!((lat - EXACT.0).abs() < 1e-6, "{kind} author: {lat}");
        assert!((lon - EXACT.1).abs() < 1e-6, "{kind} author: {lon}");
    }
}

#[tokio::test]
async fn bbox_around_the_exact_point_misses_a_blurred_item_and_its_total() {
    let app = TestApp::seeded().await;
    let (nest_id, obs_id) = alice_items(&app).await;
    let tight = [
        EXACT.1 - 0.001,
        EXACT.0 - 0.001,
        EXACT.1 + 0.001,
        EXACT.0 + 0.001,
    ];
    let cell = blur(EXACT.0, EXACT.1, 5000.0);
    let around_cell = [
        cell.1 - 0.001,
        cell.0 - 0.001,
        cell.1 + 0.001,
        cell.0 + 0.001,
    ];
    for (kind, id) in [("nests", &nest_id), ("observations", &obs_id)] {
        assert!(!present(&app, kind, id, BOB, tight).await, "{kind}");
        assert!(present(&app, kind, id, BOB, around_cell).await, "{kind}");
        assert!(present(&app, kind, id, ALICE, tight).await, "{kind}");
        assert!(present(&app, kind, id, ADMIN, tight).await, "{kind}");
        let path = format!(
            "/{kind}?bbox={},{},{},{}&include_total=true&limit=1",
            tight[0], tight[1], tight[2], tight[3]
        );
        let (_, v) = app.get(&path, BOB).await;
        assert_eq!(v["total"], 0, "{kind}: {v}");
    }
}

#[tokio::test]
async fn duplicates_never_reveal_a_blurred_neighbour() {
    let app = TestApp::seeded().await;
    let id = uid(7100);
    let mut o = obs(&id, "2026-06-01T10:00:00Z");
    o["observed_at"] = json!("2026-05-14T10:00:00+02:00");
    let (s, _) = app.post("/observations", BOB, o).await;
    assert_eq!(s, StatusCode::CREATED);
    let (_, v) = app.get(&format!("/observations/{id}"), BOB).await;
    assert_eq!(v["possible_duplicate_ids"], json!([]));
    let (_, v) = app.get(&format!("/observations/{id}"), ADMIN).await;
    assert_eq!(v["possible_duplicate_ids"], json!([OBS_SENSITIVE]));
    let (_, v) = app
        .get(&format!("/observations/{OBS_SENSITIVE}"), BOB)
        .await;
    assert_eq!(v["location_precision"], "blurred");
    assert_eq!(v["possible_duplicate_ids"], json!([]));
}

#[tokio::test]
async fn public_export_bounds_are_whole_paris_days() {
    let app = TestApp::with_args(&["--snapshot-salt", "salt-for-tests"]).await;
    app.seed().await;
    let id = uid(7200);
    let mut o = obs(&id, "2026-06-01T10:00:00Z");
    o["observed_at"] = json!("2026-05-20T14:37:00+02:00");
    let (s, _) = app.post("/observations", BOB, o).await;
    assert_eq!(s, StatusCode::CREATED);
    let member = app.token(BOB);
    let mut seen = Vec::new();
    for from in [
        "2026-05-20T14:36:00%2B02:00",
        "2026-05-20T14:38:00%2B02:00",
        "2026-05-20T23:59:00%2B02:00",
        "2026-05-20",
    ] {
        let (s, _, body) = app
            .send_raw(
                axum::http::Method::GET,
                &format!("/api/v1/exports/observations.csv?from={from}&to={from}"),
                Some(&member),
                None,
            )
            .await;
        assert_eq!(s, StatusCode::OK);
        seen.push(String::from_utf8(body.to_vec()).unwrap().contains(&id));
    }
    assert_eq!(seen, vec![true, true, true, true]);
    let (_, _, body) = app
        .send_raw(
            axum::http::Method::GET,
            "/api/v1/exports/observations.csv?from=2026-05-21",
            Some(&member),
            None,
        )
        .await;
    assert!(!String::from_utf8(body.to_vec()).unwrap().contains(&id));
}

#[tokio::test]
async fn author_filter_skips_blocked_authors() {
    let app = TestApp::seeded().await;
    let (s, _) = app
        .put(&format!("/me/blocks/{ALICE}"), BOB, json!({}))
        .await;
    assert!(s.is_success(), "{s}");
    let (_, v) = app
        .get(&format!("/observations?author_id={ALICE}"), BOB)
        .await;
    assert_eq!(v["items"], json!([]));
    let (_, v) = app.get(&format!("/nests?author_id={ALICE}"), BOB).await;
    assert_eq!(v["items"], json!([]));
}

#[tokio::test]
async fn api_responses_carry_security_headers() {
    let app = TestApp::seeded().await;
    let t = app.token(BOB);
    let (_, h, _) = app
        .send(
            axum::http::Method::GET,
            "/api/v1/observations",
            Some(&t),
            None,
        )
        .await;
    assert_eq!(h["x-content-type-options"], "nosniff");
    assert_eq!(h["x-frame-options"], "DENY");
    assert_eq!(h["strict-transport-security"], "max-age=31536000");
    assert_eq!(h["cache-control"], "no-store");
    assert!(h.contains_key("content-security-policy"));
}

#[tokio::test]
async fn list_reads_of_exact_positions_are_audited() {
    let app = TestApp::seeded().await;
    let (s, _) = app.get("/nests?view=summary", COORD).await;
    assert_eq!(s, StatusCode::OK);
    let n = app
        .count(&format!(
            "SELECT COUNT(*) FROM access_audit WHERE actor_id = '{COORD}' AND entity_id = '{NEST}'"
        ))
        .await;
    assert_eq!(n, 1);
    let (s, _) = app.get("/observations?limit=500", ADMIN).await;
    assert_eq!(s, StatusCode::OK);
    let n = app
        .count(&format!(
            "SELECT COUNT(*) FROM access_audit WHERE actor_id = '{ADMIN}' AND entity_id = '{OBS_SENSITIVE}'"
        ))
        .await;
    assert_eq!(n, 1);
}

async fn bulk(app: &TestApp, n: u32) {
    for (table, extra_cols, extra_vals) in [
        (
            "observations",
            "observed_at, breeding_index",
            "'2026-05-14T09:00:00.000Z', 4",
        ),
        ("nests", "season_year, species", "2026, 'pygargus'"),
    ] {
        sqlx::query(sqlx::AssertSqlSafe(format!(
            "WITH RECURSIVE k(i) AS (SELECT 1 UNION ALL SELECT i + 1 FROM k WHERE i < {n})
             INSERT INTO {table} (id, author_id, seq, lat, lon, blur_lat, blur_lon, created_at, updated_at, {extra_cols})
             SELECT printf('01900000-0000-7000-9000-%012d', i), '{ALICE}', 1, 48.3 + i * 0.00001, 6.7, 48.3, 6.7,
                    '2026-05-14T09:00:00.000Z', '2026-05-14T09:00:00.000Z', {extra_vals} FROM k"
        )))
        .execute(&app.state.pool)
        .await
        .expect("bulk insert");
    }
}

#[tokio::test]
async fn five_thousand_row_summaries_stay_fast() {
    let app = TestApp::seeded().await;
    bulk(&app, 5000).await;
    for path in [
        "/observations?view=summary&limit=5000",
        "/observations?view=summary&limit=5000&sort=-score",
        "/nests?view=summary&limit=5000",
    ] {
        for user in [BOB, ADMIN] {
            let t = std::time::Instant::now();
            let (s, v) = app.get(path, user).await;
            let took = t.elapsed();
            assert_eq!(s, StatusCode::OK, "{path}");
            assert_eq!(v["items"].as_array().unwrap().len(), 5000, "{path}");
            assert!(
                took < std::time::Duration::from_secs(4),
                "{path} as {user}: {took:?}"
            );
        }
    }
}
