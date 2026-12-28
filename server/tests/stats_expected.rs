mod common;

use common::TestApp;
use sauvbusard_server::seed;
use serde_json::Value;

const SALT: &[&str] = &["--snapshot-salt", "test-salt-test-salt"];

async fn qa_app() -> TestApp {
    let app = TestApp::with_args(SALT).await;
    let path = format!("{}/../qa/seed/dataset.json", env!("CARGO_MANIFEST_DIR"));
    let doc: Value = serde_json::from_slice(&std::fs::read(path).expect("dataset")).expect("json");
    seed::run_in(
        &app.state,
        &doc,
        &std::path::Path::new(env!("CARGO_MANIFEST_DIR")).join("../qa/seed"),
    )
    .await
    .expect("seed");
    app
}

fn same(a: &Value, b: &Value) -> bool {
    match (a, b) {
        (Value::Number(x), Value::Number(y)) => x.as_f64() == y.as_f64(),
        (Value::Array(x), Value::Array(y)) => {
            x.len() == y.len() && x.iter().zip(y).all(|(p, q)| same(p, q))
        }
        (Value::Object(x), Value::Object(y)) => {
            x.len() == y.len() && x.iter().all(|(k, v)| y.get(k).is_some_and(|w| same(v, w)))
        }
        _ => a == b,
    }
}

fn without_names(mut v: Value) -> Value {
    if let Some(rows) = v.as_array_mut() {
        for r in rows {
            if let Some(o) = r.as_object_mut() {
                o.remove("name");
            }
        }
    }
    v
}

async fn fetch(app: &TestApp, path: &str) -> Value {
    let (status, _, body) = app.member_get(path).await;
    assert_eq!(status, 200, "{path}: {body}");
    body
}

fn query(key: &str, with_species: bool) -> String {
    let mut parts = key.split('.');
    let mut q: Vec<String> = Vec::new();
    for part in parts.by_ref() {
        if let Some(y) = part.strip_prefix('y') {
            q.push(format!("year={y}"));
        } else if let Some(d) = part.strip_prefix('d') {
            q.push(format!("departement={d}"));
        } else if let Some(r) = part.strip_prefix('r') {
            q.push(format!("region={r}"));
        } else if with_species {
            q.push(format!("species={part}"));
        }
    }
    q.join("&")
}

#[tokio::test]
async fn stats_reproduce_the_qa_expected_file() {
    let app = qa_app().await;
    let path = format!("{}/../qa/seed/expected.json", env!("CARGO_MANIFEST_DIR"));
    let expected: Value =
        serde_json::from_slice(&std::fs::read(path).expect("expected")).expect("json");

    for (key, want) in expected["summary"].as_object().expect("summary") {
        let got = fetch(&app, &format!("/stats/summary?{}", query(key, true))).await;
        assert!(same(&got, want), "summary {key}\n got: {got}\nwant: {want}");
    }
    for (key, want) in expected["areas"].as_object().expect("areas") {
        let (level, rest) = key.split_once('.').expect("level.year");
        let got = fetch(
            &app,
            &format!("/stats/areas?level={level}&{}", query(rest, false)),
        )
        .await;
        assert!(
            same(&without_names(got.clone()), want),
            "areas {key}\n got: {got}\nwant: {want}"
        );
        for row in got.as_array().expect("rows") {
            assert!(row["name"].as_str().is_some_and(|n| !n.is_empty()));
        }
    }
    for (key, want) in expected["years"].as_object().expect("years") {
        let q = match key.as_str() {
            "d54" => "departement=54",
            "cyaneus" => "species=cyaneus",
            _ => "",
        };
        let got = fetch(&app, &format!("/stats/years?{q}")).await;
        assert!(same(&got, want), "years {key}\n got: {got}\nwant: {want}");
    }
    for (endpoint, section) in [("habitats", "habitats"), ("protections", "protections")] {
        for (key, want) in expected[section].as_object().expect("section") {
            let got = fetch(&app, &format!("/stats/{endpoint}?{}", query(key, false))).await;
            assert!(
                same(&got, want),
                "{endpoint} {key}\n got: {got}\nwant: {want}"
            );
        }
    }
}

#[tokio::test]
async fn phenology_and_effort_are_consistent_with_summary() {
    let app = qa_app().await;
    let weeks = fetch(&app, "/stats/phenology?year=2026").await;
    let summary = fetch(&app, "/stats/summary?year=2026").await;
    let rows = weeks.as_array().expect("weeks");
    assert!(!rows.is_empty());
    let numbers: Vec<i64> = rows
        .iter()
        .map(|r| r["week"].as_i64().expect("week"))
        .collect();
    assert!(numbers.windows(2).all(|w| w[0] < w[1]));
    assert!(numbers.iter().all(|w| (1..=53).contains(w)));
    let obs: i64 = rows
        .iter()
        .map(|r| r["observations"].as_i64().unwrap_or(0))
        .sum();
    assert_eq!(
        obs,
        summary["totals"]["observations"].as_i64().expect("obs")
    );
    for r in rows {
        assert!(r["breeding_observations"].as_i64() <= r["observations"].as_i64());
    }

    let effort = fetch(&app, "/stats/effort").await;
    let months = effort["months"].as_array().expect("months");
    assert!(!months.is_empty());
    let all = fetch(&app, "/stats/summary").await;
    assert_eq!(
        effort["totals"]["observations"], all["totals"]["observations"],
        "effort totals count every non-deleted observation"
    );
    let sum: i64 = months
        .iter()
        .map(|m| m["observations"].as_i64().unwrap_or(0))
        .sum();
    assert_eq!(
        sum,
        effort["totals"]["observations"].as_i64().expect("total")
    );
    assert!(effort["totals"]["month"].is_null());
    assert!(effort["totals"]["observer_days"].as_i64() >= effort["totals"]["observers"].as_i64());
}

#[tokio::test]
async fn invalid_parameters_are_rejected_and_results_are_cached() {
    let app = TestApp::seeded().await;
    let (status, _, body) = app.member_get("/stats/areas").await;
    assert_eq!(status, 422);
    assert_eq!(body["code"], "validation");
    let (status, _, _) = app.member_get("/stats/areas?level=commune").await;
    assert_eq!(status, 422);
    let (status, _, _) = app.member_get("/stats/summary?species=dodo").await;
    assert_eq!(status, 422);
    let (status, _, _) = app.member_get("/stats/summary?year=abc").await;
    assert_eq!(status, 422);

    sauvbusard_server::stats::clear_cache();
    let before = fetch(&app, "/stats/summary").await;
    sqlx::query("UPDATE observations SET deleted_at = '2026-05-20T00:00:00.000Z'")
        .execute(&app.state.pool)
        .await
        .expect("update");
    let cached = fetch(&app, "/stats/summary").await;
    assert_eq!(before, cached);
    sauvbusard_server::stats::clear_cache();
    let fresh = fetch(&app, "/stats/summary").await;
    assert_eq!(fresh["totals"]["observations"], 0);
}

#[tokio::test]
async fn empty_database_returns_empty_collections_and_null_rates() {
    let app = TestApp::new().await;
    sauvbusard_server::stats::clear_cache();
    let summary = fetch(&app, "/stats/summary").await;
    assert_eq!(summary["species"].as_array().map(Vec::len), Some(0));
    assert!(summary["year"].is_null());
    assert!(summary["totals"]["success_rate"].is_null());
    assert_eq!(fetch(&app, "/stats/years").await, serde_json::json!([]));
    let effort = fetch(&app, "/stats/effort").await;
    assert!(effort["totals"]["observations_per_observer_day"].is_null());
}

#[tokio::test]
async fn a_value_holding_a_separator_does_not_share_another_query_cache_entry() {
    let app = qa_app().await;
    let legit = "/stats/summary?territory=all&departement=54&region=44";
    sauvbusard_server::stats::clear_cache();
    let clean = fetch(&app, legit).await;
    sauvbusard_server::stats::clear_cache();
    let (_, _, crafted) = app
        .member_get("/stats/summary?territory=all&departement=54%26region=44")
        .await;
    assert_ne!(crafted, clean);
    assert_eq!(fetch(&app, legit).await, clean);
}
