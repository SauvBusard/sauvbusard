mod common;

use axum::http::{Method, StatusCode, header};
use common::{ADMIN, ALICE, BOB, COORD, TestApp, nest, uid};
use sauvbusard_server::exports::public::{self, OBS_COLUMNS, nest_columns, paris_date};
use sauvbusard_server::geo::blur;
use serde_json::Value;

const SALT: &str = "test-salt-test-salt";
const ARGS: &[&str] = &["--snapshot-salt", SALT];

async fn app() -> TestApp {
    let app = TestApp::with_args(ARGS).await;
    app.seed().await;
    app
}

fn parse_csv(bytes: &[u8]) -> (Vec<String>, Vec<Vec<String>>) {
    let mut r = csv::Reader::from_reader(bytes);
    let header = r
        .headers()
        .expect("header")
        .iter()
        .map(String::from)
        .collect();
    let rows = r
        .records()
        .map(|x| x.expect("row").iter().map(String::from).collect())
        .collect();
    (header, rows)
}

async fn csv_of(
    app: &TestApp,
    path: &str,
    token: Option<&str>,
) -> (Vec<String>, Vec<Vec<String>>, String) {
    let member = match token {
        Some(t) => t.to_string(),
        None => app.member_token().await,
    };
    let (status, headers, bytes) = app
        .send_raw(Method::GET, &format!("/api/v1{path}"), Some(&member), None)
        .await;
    assert_eq!(
        status,
        StatusCode::OK,
        "{path}: {}",
        String::from_utf8_lossy(&bytes)
    );
    let ct = headers[header::CONTENT_TYPE]
        .to_str()
        .expect("ct")
        .to_string();
    assert!(ct.starts_with("text/csv"), "{ct}");
    assert!(
        headers[header::CONTENT_DISPOSITION]
            .to_str()
            .expect("cd")
            .starts_with("attachment")
    );
    let text = String::from_utf8(bytes).expect("utf8");
    assert!(!text.starts_with('\u{feff}'));
    let (h, r) = parse_csv(text.as_bytes());
    (h, r, text)
}

fn col(header: &[String], name: &str) -> usize {
    header
        .iter()
        .position(|c| c == name)
        .unwrap_or_else(|| panic!("column {name}"))
}

#[tokio::test]
async fn observation_csv_has_exact_columns_and_no_personal_data() {
    let app = app().await;
    let (header, rows, text) = csv_of(&app, "/exports/observations.csv", None).await;
    assert_eq!(header, OBS_COLUMNS);
    assert_eq!(rows.len(), 6);
    for forbidden in [
        "alice",
        "bob_test",
        "Alice Fictive",
        "example.test",
        "Note fictive",
        "Autre note",
        "48.69012",
        "6.18234",
        "48.68123",
        "6.15456",
        "T09:",
        "T07:",
        "09:32",
        "+02:00",
        "author",
        "notes",
    ] {
        assert!(!text.contains(forbidden), "leaked {forbidden}");
    }
    let pid = col(&header, "observer_pid");
    let alice = public::pid(SALT, Some(ALICE));
    let bob = public::pid(SALT, Some(BOB));
    assert_eq!(alice.as_str().expect("pid").len(), 12);
    assert_ne!(alice, bob);
    assert!(
        rows.iter()
            .all(|r| r[pid] == alice.as_str().unwrap() || r[pid] == bob.as_str().unwrap())
    );
    assert!(!rows.iter().any(|r| r[pid].contains(ALICE)));
}

#[tokio::test]
async fn coordinates_are_blurred_when_sensitive_and_rounded_otherwise() {
    let app = app().await;
    let (header, rows, _) = csv_of(&app, "/exports/observations.csv", None).await;
    let (id, lat, lon, prec, idx, date) = (
        col(&header, "obs_id"),
        col(&header, "lat"),
        col(&header, "lon"),
        col(&header, "location_precision"),
        col(&header, "breeding_index"),
        col(&header, "observed_on"),
    );
    let sensitive = rows
        .iter()
        .find(|r| r[id].ends_with("201"))
        .expect("sensitive");
    let (blat, blon) = blur(48.69012, 6.18234, 5000.0);
    assert_eq!(sensitive[prec], "blurred");
    assert_eq!(sensitive[lat].parse::<f64>().expect("lat"), blat);
    assert_eq!(sensitive[lon].parse::<f64>().expect("lon"), blon);
    assert_eq!(sensitive[date], "2026-05-14");
    let plain = rows.iter().find(|r| r[id].ends_with("202")).expect("plain");
    assert_eq!(plain[prec], "rounded");
    assert_eq!(plain[lat], "48.7");
    assert_eq!(plain[lon], "6.2");
    for r in &rows {
        let sensitive = r[idx].parse::<i64>().expect("index") >= 3;
        assert_eq!(r[prec], if sensitive { "blurred" } else { "rounded" });
        if !sensitive {
            let decimals = |s: &str| s.split('.').nth(1).map_or(0, str::len);
            assert!(decimals(&r[lat]) <= 2 && decimals(&r[lon]) <= 2);
        }
    }
    let tagged = rows
        .iter()
        .find(|r| r[id].ends_with("203"))
        .expect("tagged");
    assert_eq!(tagged[col(&header, "wing_tag_code")], "A12");
    assert_eq!(tagged[col(&header, "ring_number")], "FICTIF-1");
    assert_eq!(tagged[col(&header, "melanistic")], "false");
}

#[tokio::test]
async fn observed_on_uses_the_paris_calendar_date() {
    let at = |s: &str| {
        chrono::NaiveDateTime::parse_from_str(s, "%Y-%m-%dT%H:%M:%S")
            .expect("date")
            .and_utc()
    };
    assert_eq!(
        paris_date(at("2026-03-28T22:30:00")).to_string(),
        "2026-03-28"
    );
    assert_eq!(
        paris_date(at("2026-03-29T22:30:00")).to_string(),
        "2026-03-30"
    );
    assert_eq!(
        paris_date(at("2026-10-24T22:30:00")).to_string(),
        "2026-10-25"
    );
    assert_eq!(
        paris_date(at("2026-10-25T22:30:00")).to_string(),
        "2026-10-25"
    );
    assert_eq!(
        paris_date(at("2026-12-31T23:30:00")).to_string(),
        "2027-01-01"
    );

    let app = app().await;
    let mut late = common::obs(&uid(900), "2026-07-01T23:40:00.000Z");
    late["observed_at"] = Value::from("2026-07-01T23:40:00.000Z");
    let (status, _) = app.post("/observations", ALICE, late).await;
    assert_eq!(status, StatusCode::CREATED);
    let (header, rows, _) = csv_of(&app, "/exports/observations.csv", None).await;
    let row = rows
        .iter()
        .find(|r| r[col(&header, "obs_id")] == uid(900))
        .expect("row");
    assert_eq!(row[col(&header, "observed_on")], "2026-07-02");
    assert_eq!(row[col(&header, "year")], "2026");
    assert_eq!(row[col(&header, "iso_week")], "27");
}

#[tokio::test]
async fn observation_filters_apply() {
    let app = app().await;
    let (header, rows, _) = csv_of(&app, "/exports/observations.csv?species=cyaneus", None).await;
    let sp = col(&header, "species");
    assert_eq!(rows.len(), 2);
    assert!(rows.iter().all(|r| r[sp] == "cyaneus"));
    let (_, rows, _) = csv_of(
        &app,
        "/exports/observations.csv?from=2026-05-16&to=2026-05-16",
        None,
    )
    .await;
    assert_eq!(rows.len(), 3);
    let (_, rows, _) = csv_of(&app, "/exports/observations.csv?departement=88", None).await;
    assert_eq!(rows.len(), 3);
    let (_, rows, _) = csv_of(
        &app,
        "/exports/observations.csv?region=44&departement=54",
        None,
    )
    .await;
    assert_eq!(rows.len(), 3);
    let (status, _, _) = app
        .member_get("/exports/observations.csv?species=dodo")
        .await;
    assert_eq!(status, 422);
}

#[tokio::test]
async fn deleted_observations_are_excluded() {
    let app = app().await;
    assert_eq!(
        app.delete(&format!("/observations/{}", common::OBS_PLAIN), ALICE)
            .await,
        StatusCode::NO_CONTENT
    );
    let (_, rows, _) = csv_of(&app, "/exports/observations.csv", None).await;
    assert_eq!(rows.len(), 5);
}

#[tokio::test]
async fn geojson_matches_the_csv_rows() {
    let app = app().await;
    let (header, rows, _) = csv_of(&app, "/exports/observations.csv", None).await;
    let (status, headers, body) = app.member_get("/exports/observations.geojson").await;
    assert_eq!(status, 200);
    assert!(
        headers[header::CONTENT_TYPE]
            .to_str()
            .expect("ct")
            .starts_with("application/geo+json")
    );
    assert_eq!(body["type"], "FeatureCollection");
    let features = body["features"].as_array().expect("features");
    assert_eq!(features.len(), rows.len());
    let lat = col(&header, "lat");
    let lon = col(&header, "lon");
    for (f, r) in features.iter().zip(&rows) {
        assert_eq!(f["geometry"]["type"], "Point");
        assert_eq!(
            f["geometry"]["coordinates"][0].as_f64(),
            r[lon].parse::<f64>().ok()
        );
        assert_eq!(
            f["geometry"]["coordinates"][1].as_f64(),
            r[lat].parse::<f64>().ok()
        );
        let props = f["properties"].as_object().expect("props");
        assert!(!props.contains_key("lat") && !props.contains_key("lon"));
        assert_eq!(props.len(), OBS_COLUMNS.len() - 2);
    }
}

#[tokio::test]
async fn public_nest_csv_is_blurred_and_never_personal() {
    let app = app().await;
    let (header, rows, text) = csv_of(&app, "/exports/nests.csv", None).await;
    assert_eq!(header, nest_columns(false));
    assert_eq!(rows.len(), 1);
    for forbidden in [
        "example.test",
        "agriculteur",
        "00 00 00 00",
        "Lieu-dit fictif",
        "54395",
        "Remarque fictive",
        "48.69012",
        "6.18234",
        "national_code",
        "lieu_dit",
        "commune",
        "remarks",
        "failure_cause",
        "farmer_contact",
    ] {
        assert!(!text.contains(forbidden), "leaked {forbidden}");
    }
    let (blat, blon) = blur(48.69012, 6.18234, 5000.0);
    assert_eq!(
        rows[0][col(&header, "lat")].parse::<f64>().expect("lat"),
        blat
    );
    assert_eq!(
        rows[0][col(&header, "lon")].parse::<f64>().expect("lon"),
        blon
    );
    assert_eq!(
        rows[0][col(&header, "observer_pid")],
        public::pid(SALT, Some(ALICE)).as_str().unwrap()
    );
    let (_, none, _) = csv_of(&app, "/exports/nests.csv?year=2025", None).await;
    assert!(none.is_empty());
}

#[tokio::test]
async fn exact_nest_export_requires_a_coordinator_or_admin_and_is_audited() {
    let app = app().await;
    let path = "/api/v1/exports/nests.csv?exact=true";
    let (status, _, _) = app.send(Method::GET, path, None, None).await;
    assert_eq!(status, StatusCode::UNAUTHORIZED);
    for user in [ALICE, BOB] {
        let t = app.token(user);
        let (status, _, _) = app.send(Method::GET, path, Some(&t), None).await;
        assert_eq!(status, StatusCode::FORBIDDEN);
    }

    let outside = {
        let mut n = nest(&uid(950), "2026-06-01T00:00:00.000Z");
        n["lat"] = Value::from(48.17234);
        n["lon"] = Value::from(6.45123);
        n["lieu_dit"] = Value::from("Lieu-dit hors secteur");
        n["farmer_contact"] = Value::from("hors-secteur@example.test");
        n
    };
    let (status, _) = app.post("/nests", ALICE, outside).await;
    assert_eq!(status, StatusCode::CREATED);

    let t = app.token(COORD);
    let (status, headers, bytes) = app.send_raw(Method::GET, path, Some(&t), None).await;
    assert_eq!(status, StatusCode::OK);
    assert!(
        headers[header::CONTENT_DISPOSITION]
            .to_str()
            .expect("cd")
            .contains("nests")
    );
    let text = String::from_utf8(bytes).expect("utf8");
    let (header, rows) = parse_csv(text.as_bytes());
    assert_eq!(header, nest_columns(true));
    assert_eq!(
        &header[..5],
        [
            "nest_id",
            "national_code",
            "local_code",
            "commune_insee",
            "lieu_dit"
        ]
    );
    assert_eq!(&header[header.len() - 2..], ["failure_cause", "remarks"]);
    assert_eq!(rows.len(), 1, "coordinator only sees nests of own sectors");
    assert_eq!(rows[0][col(&header, "lat")], "48.69012");
    assert_eq!(rows[0][col(&header, "lieu_dit")], "Lieu-dit fictif");
    assert_eq!(rows[0][col(&header, "commune_insee")], "54395");
    assert_eq!(rows[0][col(&header, "remarks")], "Remarque fictive");
    assert!(!text.contains("example.test") && !text.contains("00 00 00 00"));

    let t = app.token(ADMIN);
    let (status, _, bytes) = app.send_raw(Method::GET, path, Some(&t), None).await;
    assert_eq!(status, StatusCode::OK);
    let (header, rows) = parse_csv(&bytes);
    assert_eq!(rows.len(), 2);
    assert!(
        rows.iter()
            .any(|r| r[col(&header, "lieu_dit")] == "Lieu-dit hors secteur")
    );
    assert!(!String::from_utf8_lossy(&bytes).contains("hors-secteur@example.test"));

    let audit: Vec<(String, String, String)> = sqlx::query_as(
        "SELECT actor_id, entity_type, entity_id FROM access_audit WHERE entity_type = 'export' ORDER BY actor_id",
    )
    .fetch_all(&app.state.pool)
    .await
    .expect("audit");
    assert_eq!(
        audit,
        vec![
            (
                ADMIN.to_string(),
                "export".to_string(),
                "exact=true".to_string()
            ),
            (
                COORD.to_string(),
                "export".to_string(),
                "exact=true".to_string()
            ),
        ]
    );
}

#[tokio::test]
async fn exports_need_the_snapshot_salt() {
    let app = TestApp::seeded().await;
    let (status, _, body) = app.member_get("/exports/observations.csv").await;
    assert_eq!(status, StatusCode::SERVICE_UNAVAILABLE);
    assert!(
        body["detail"]
            .as_str()
            .is_some_and(|d| d.contains("SNAPSHOT_SALT"))
    );
}

#[tokio::test]
async fn exact_nest_export_can_target_one_nest_the_caller_may_see() {
    let app = app().await;
    let mut outside = nest(&uid(950), "2026-06-01T00:00:00.000Z");
    outside["lat"] = Value::from(48.17234);
    outside["lon"] = Value::from(6.45123);
    outside["lieu_dit"] = Value::from("Lieu-dit hors secteur");
    let (status, _) = app.post("/nests", ALICE, outside).await;
    assert_eq!(status, StatusCode::CREATED);
    let inside: String = sqlx::query_scalar(
        "SELECT id FROM nests WHERE sector_id IN (SELECT sector_id FROM sector_coordinators WHERE user_id = ?) AND deleted_at IS NULL",
    )
    .bind(COORD)
    .fetch_one(&app.state.pool)
    .await
    .expect("nest in the coordinator sector");
    let outside_id = uid(950);

    let coord = app.token(COORD);
    let path = |id: &str| format!("/api/v1/exports/nests.csv?exact=true&nest_id={id}");
    let (status, _, bytes) = app
        .send_raw(Method::GET, &path(&outside_id), Some(&coord), None)
        .await;
    assert_eq!(
        status,
        StatusCode::FORBIDDEN,
        "{}",
        String::from_utf8_lossy(&bytes)
    );
    let (status, _, _) = app
        .send_raw(Method::GET, &path(&uid(951)), Some(&coord), None)
        .await;
    assert_eq!(status, StatusCode::NOT_FOUND);
    let observer = app.token(ALICE);
    let (status, _, _) = app
        .send_raw(Method::GET, &path(&inside), Some(&observer), None)
        .await;
    assert_eq!(status, StatusCode::FORBIDDEN);

    let (status, _, bytes) = app
        .send_raw(Method::GET, &path(&inside), Some(&coord), None)
        .await;
    assert_eq!(status, StatusCode::OK);
    let (header, rows) = parse_csv(&bytes);
    assert_eq!(rows.len(), 1);
    assert_eq!(rows[0][col(&header, "nest_id")], inside);
    assert_eq!(rows[0][col(&header, "lieu_dit")], "Lieu-dit fictif");

    let admin = app.token(ADMIN);
    let (status, _, bytes) = app
        .send_raw(Method::GET, &path(&outside_id), Some(&admin), None)
        .await;
    assert_eq!(status, StatusCode::OK);
    let (header, rows) = parse_csv(&bytes);
    assert_eq!(rows.len(), 1);
    assert_eq!(rows[0][col(&header, "lieu_dit")], "Lieu-dit hors secteur");

    let audited: Vec<(String, String)> = sqlx::query_as(
        "SELECT actor_id, entity_id FROM access_audit WHERE entity_type = 'nest' AND entity_id IN (?, ?) ORDER BY actor_id",
    )
    .bind(&inside)
    .bind(&outside_id)
    .fetch_all(&app.state.pool)
    .await
    .expect("audit");
    assert_eq!(
        audited,
        vec![
            (ADMIN.to_string(), outside_id.clone()),
            (COORD.to_string(), inside.clone())
        ]
    );

    let (header, rows, _) = csv_of(
        &app,
        &format!("/exports/nests.csv?nest_id={inside}&year=2026"),
        None,
    )
    .await;
    assert_eq!(header, nest_columns(false));
    assert!(rows.len() >= 2, "the public export ignores nest_id");
    assert!(!header.contains(&"lieu_dit".to_string()));
}
