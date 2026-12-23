mod common;

use axum::http::StatusCode;
use common::*;
use serde_json::{Value, json};

const WINTER_NIGHT: &str = "2026-12-23T23:30:00Z";
const SUMMER_NIGHT: &str = "2026-06-09T22:30:00Z";
const NEW_YEAR_NIGHT: &str = "2025-12-31T23:30:00Z";

fn ids(v: &Value) -> Vec<String> {
    v["items"]
        .as_array()
        .expect("items")
        .iter()
        .map(|i| i["id"].as_str().expect("id").to_string())
        .collect()
}

async fn ids_at(app: &TestApp, path: &str, user: &str) -> Vec<String> {
    let (s, v) = app.get(path, user).await;
    assert_eq!(s, StatusCode::OK, "{path}: {v}");
    ids(&v)
}

async fn observe(app: &TestApp, n: u32, at: &str) -> String {
    let id = uid(n);
    let mut body = obs(&id, "2026-12-01T08:00:00Z");
    body["observed_at"] = json!(at);
    let (s, v) = app.post("/observations", ALICE, body).await;
    assert_eq!(s, StatusCode::CREATED, "{v}");
    id
}

#[tokio::test]
async fn observation_dates_and_years_mean_paris_days() {
    let app = TestApp::seeded().await;
    let winter = observe(&app, 9701, WINTER_NIGHT).await;
    let summer = observe(&app, 9702, SUMMER_NIGHT).await;
    let new_year = observe(&app, 9703, NEW_YEAR_NIGHT).await;
    for (id, day, before) in [
        (&winter, "2026-12-24", "2026-12-23"),
        (&summer, "2026-06-10", "2026-06-09"),
        (&new_year, "2026-01-01", "2025-12-31"),
    ] {
        let on_day = ids_at(
            &app,
            &format!("/observations?mine=true&from={day}&to={day}"),
            ALICE,
        )
        .await;
        assert!(on_day.contains(id), "{id} on {day}");
        let day_before = ids_at(
            &app,
            &format!("/observations?mine=true&from={before}&to={before}"),
            ALICE,
        )
        .await;
        assert!(!day_before.contains(id), "{id} not on {before}");
    }
    assert!(
        ids_at(&app, "/observations?mine=true&year=2026", ALICE)
            .await
            .contains(&new_year)
    );
    assert!(
        !ids_at(&app, "/observations?mine=true&year=2025", ALICE)
            .await
            .contains(&new_year)
    );
}

#[tokio::test]
async fn media_follow_the_paris_day_of_their_observation() {
    let app = TestApp::seeded().await;
    let parent = observe(&app, 9711, SUMMER_NIGHT).await;
    app.insert_photo(&uid(9712), Some(&parent), None, ALICE)
        .await;
    let parents = |day: &'static str| {
        let app = &app;
        async move {
            let (s, v) = app
                .get(&format!("/media?mine=true&from={day}&to={day}"), ALICE)
                .await;
            assert_eq!(s, StatusCode::OK, "{v}");
            v["items"]
                .as_array()
                .expect("items")
                .iter()
                .map(|m| m["parent_id"].as_str().unwrap_or_default().to_string())
                .collect::<Vec<_>>()
        }
    };
    assert!(parents("2026-06-10").await.contains(&parent));
    assert!(!parents("2026-06-09").await.contains(&parent));
}

#[tokio::test]
async fn effort_statistics_count_the_paris_month_and_year() {
    let app = TestApp::seeded().await;
    observe(&app, 9721, NEW_YEAR_NIGHT).await;
    let (s, v) = app.get("/stats/effort?year=2026", ALICE).await;
    assert_eq!(s, StatusCode::OK, "{v}");
    let january = v["months"]
        .as_array()
        .expect("months")
        .iter()
        .find(|m| m["month"] == 1)
        .cloned()
        .unwrap_or(Value::Null);
    assert_eq!(january["observations"], 1, "{v}");
    let (_, v) = app.get("/stats/effort?year=2025", ALICE).await;
    assert!(
        !v["months"]
            .as_array()
            .expect("months")
            .iter()
            .any(|m| m["month"] == 12),
        "{v}"
    );
}

#[tokio::test]
async fn admin_journals_filter_on_paris_days() {
    let app = TestApp::seeded().await;
    sqlx::query("INSERT INTO admin_events (id, actor_id, actor_pseudonym, action, target_type, target_id, at) VALUES ('ev-night', ?, 'admin_test', 'sector_created', 'sector', 's1', '2026-12-23T23:30:00.000Z')")
        .bind(ADMIN)
        .execute(&app.state.pool)
        .await
        .expect("event");
    let events = |day: &'static str| {
        let app = &app;
        async move {
            let (s, v) = app
                .get(&format!("/admin/events?from={day}&to={day}"), ADMIN)
                .await;
            assert_eq!(s, StatusCode::OK, "{v}");
            v["items"]
                .as_array()
                .expect("items")
                .iter()
                .any(|e| e["id"] == "ev-night")
        }
    };
    assert!(events("2026-12-24").await);
    assert!(!events("2026-12-23").await);

    sqlx::query("INSERT INTO access_audit (actor_id, actor_pseudonym, entity_type, entity_id, day, first_at) VALUES (?, 'admin_test', 'export', 'snapshot/nuit.csv', '2026-12-24', '2026-12-23T23:30:00.000Z')")
        .bind(ADMIN)
        .execute(&app.state.pool)
        .await
        .expect("audit");
    let audit = |day: &'static str| {
        let app = &app;
        async move {
            let (s, v) = app
                .get(&format!("/admin/audit?from={day}&to={day}"), ADMIN)
                .await;
            assert_eq!(s, StatusCode::OK, "{v}");
            v["items"]
                .as_array()
                .expect("items")
                .iter()
                .any(|e| e["entity_id"] == "snapshot/nuit.csv")
        }
    };
    assert!(audit("2026-12-24").await);
    assert!(!audit("2026-12-23").await);
}
