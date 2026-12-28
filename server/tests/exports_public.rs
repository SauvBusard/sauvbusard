mod common;

use axum::http::{Method, StatusCode, header};
use common::{ADMIN, ALICE, BOB, COORD, TestApp, nest, uid};
use sauvbusard_server::exports::public::{self, OBS_COLUMNS, nest_columns, paris_date};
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
        "T09:",
        "T07:",
        "09:32",
        "+02:00",
        "author",
        "notes",
    ] {
        assert!(!text.contains(forbidden), "leaked {forbidden}");
    }
    for exact in ["48.69012", "6.18234", "48.68123", "6.15456"] {
        assert!(text.contains(exact), "missing exact coordinate {exact}");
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
async fn exports_and_snapshot_carry_exact_positions() {
    let app = app().await;
    let (header, rows, _) = csv_of(&app, "/exports/observations.csv", None).await;
    let (id, lat, lon, prec, date) = (
        col(&header, "obs_id"),
        col(&header, "lat"),
        col(&header, "lon"),
        col(&header, "location_precision"),
        col(&header, "observed_on"),
    );
    let sensitive = rows
        .iter()
        .find(|r| r[id].ends_with("201"))
        .expect("sensitive");
    assert_eq!(sensitive[prec], "exact");
    assert_eq!(sensitive[lat], "48.69012");
    assert_eq!(sensitive[lon], "6.18234");
    assert_eq!(sensitive[date], "2026-05-14");
    let plain = rows.iter().find(|r| r[id].ends_with("202")).expect("plain");
    assert_eq!(plain[prec], "exact");
    assert_eq!(plain[lat], "48.70123");
    assert!(rows.iter().all(|r| r[prec] == "exact"));

    let out = app.dir.path().join("snapshot-exact");
    sauvbusard_server::snapshot::generate(&app.state.pool, &app.state.config, &out)
        .await
        .expect("snapshot");
    let csv = std::fs::read(out.join("observations.csv")).expect("observations.csv");
    let (h, snap) = parse_csv(&csv);
    let s = snap
        .iter()
        .find(|r| r[col(&h, "obs_id")].ends_with("201"))
        .expect("sensitive in snapshot");
    assert_eq!(s[col(&h, "lat")], "48.69012");
    assert_eq!(s[col(&h, "location_precision")], "exact");
    let nests = std::fs::read(out.join("nests.csv")).expect("nests.csv");
    let (h, snap) = parse_csv(&nests);
    assert_eq!(snap[0][col(&h, "lat")], "48.69012");
    assert_eq!(snap[0][col(&h, "lon")], "6.18234");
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
async fn public_nest_csv_is_exact_and_never_personal() {
    let app = app().await;
    let (header, rows, text) = csv_of(&app, "/exports/nests.csv", None).await;
    assert_eq!(header, nest_columns(false));
    assert_eq!(rows.len(), 1);
    for forbidden in [
        "example.test",
        "agriculteur",
        "00 00 00 00",
        "farmer_contact",
    ] {
        assert!(!text.contains(forbidden), "leaked {forbidden}");
    }
    assert_eq!(rows[0][col(&header, "lat")], "48.69012");
    assert_eq!(rows[0][col(&header, "lon")], "6.18234");
    assert_eq!(
        rows[0][col(&header, "observer_pid")],
        public::pid(SALT, Some(ALICE)).as_str().unwrap()
    );
    let (_, none, _) = csv_of(&app, "/exports/nests.csv?year=2025", None).await;
    assert!(none.is_empty());
}

#[tokio::test]
async fn exact_nest_export_is_a_national_export_audited_as_export() {
    let app = app().await;
    let path = "/api/v1/exports/nests.csv?exact=true";
    let (status, _, v) = app
        .send(Method::GET, path, Some(&app.token(BOB)), None)
        .await;
    assert_eq!(
        (status, v["code"].as_str(), v["required_grade"].as_str()),
        (
            StatusCode::FORBIDDEN,
            Some("grade_insufficient"),
            Some("data_manager")
        )
    );
    sqlx::query("UPDATE users SET role = 'data_manager' WHERE id IN (?, ?)")
        .bind(BOB)
        .bind(COORD)
        .execute(&app.state.pool)
        .await
        .expect("grade");
    let (status, _, _) = app.send(Method::GET, path, None, None).await;
    assert_eq!(status, StatusCode::UNAUTHORIZED);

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

    for user in [BOB, COORD, ADMIN] {
        let t = app.token(user);
        let (status, headers, bytes) = app.send_raw(Method::GET, path, Some(&t), None).await;
        assert_eq!(status, StatusCode::OK, "{user}");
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
        assert_eq!(rows.len(), 2, "every nest, whatever the sector");
        let mine = rows
            .iter()
            .find(|r| r[col(&header, "lieu_dit")] == "Lieu-dit fictif")
            .expect("seeded nest");
        assert_eq!(mine[col(&header, "lat")], "48.69012");
        assert_eq!(mine[col(&header, "commune_insee")], "54395");
        assert_eq!(mine[col(&header, "remarks")], "Remarque fictive");
        assert!(
            rows.iter()
                .any(|r| r[col(&header, "lieu_dit")] == "Lieu-dit hors secteur")
        );
        assert!(!text.contains("example.test") && !text.contains("00 00 00 00"));
    }

    let audit: Vec<(String, String, String)> = sqlx::query_as(
        "SELECT actor_id, entity_type, entity_id FROM access_audit ORDER BY actor_id",
    )
    .fetch_all(&app.state.pool)
    .await
    .expect("audit");
    let entry = |who: &str| {
        (
            who.to_string(),
            "export".to_string(),
            "exports/nests.csv?exact=true".to_string(),
        )
    };
    assert_eq!(audit, vec![entry(ADMIN), entry(COORD), entry(BOB)]);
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
async fn exact_nest_export_can_target_one_nest() {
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

    let path = |id: &str| format!("/api/v1/exports/nests.csv?exact=true&nest_id={id}");
    let observer = app.token(BOB);
    let (status, _, _) = app
        .send_raw(Method::GET, &path(&uid(951)), Some(&observer), None)
        .await;
    assert_eq!(status, StatusCode::NOT_FOUND);

    for (id, lieu) in [
        (&inside, "Lieu-dit fictif"),
        (&outside_id, "Lieu-dit hors secteur"),
    ] {
        let (status, _, bytes) = app
            .send_raw(Method::GET, &path(id), Some(&observer), None)
            .await;
        assert_eq!(
            status,
            StatusCode::OK,
            "{}",
            String::from_utf8_lossy(&bytes)
        );
        let (header, rows) = parse_csv(&bytes);
        assert_eq!(rows.len(), 1);
        assert_eq!(&rows[0][col(&header, "nest_id")], id);
        assert_eq!(rows[0][col(&header, "lieu_dit")], lieu);
    }

    let per_nest: i64 =
        sqlx::query_scalar("SELECT COUNT(*) FROM access_audit WHERE entity_type = 'nest'")
            .fetch_one(&app.state.pool)
            .await
            .expect("audit");
    assert_eq!(per_nest, 0);

    let (header, rows, _) = csv_of(
        &app,
        &format!("/exports/nests.csv?nest_id={inside}&year=2026"),
        None,
    )
    .await;
    assert_eq!(header, nest_columns(false));
    assert!(rows.len() >= 2, "the default export ignores nest_id");
    assert!(!header.contains(&"lieu_dit".to_string()));
}

#[tokio::test]
async fn csv_exports_neutralise_spreadsheet_formulas_but_the_snapshot_stays_verbatim() {
    let app = app().await;
    let mut n = nest(&uid(960), "2026-06-01T00:00:00.000Z");
    n["remarks"] = Value::from("=1+1");
    n["lieu_dit"] = Value::from("@SUM(1)");
    n["brood_stage_first_visit"] = Value::from("+A1");
    let (status, v) = app.post("/nests", ALICE, n).await;
    assert_eq!(status, StatusCode::CREATED, "{v}");
    let mut o = common::obs(&uid(961), "2026-06-01T00:00:00.000Z");
    o["tag_status"] = Value::from("read");
    o["wing_tag_code"] = Value::from("=1+1");
    let (status, v) = app.post("/observations", ALICE, o).await;
    assert_eq!(status, StatusCode::CREATED, "{v}");

    let (header, rows, _) = csv_of(&app, "/exports/nests.csv?exact=true", None).await;
    let row = rows
        .iter()
        .find(|r| r[col(&header, "nest_id")] == uid(960))
        .expect("nest");
    assert_eq!(row[col(&header, "remarks")], "'=1+1");
    assert_eq!(row[col(&header, "lieu_dit")], "'@SUM(1)");
    assert_eq!(row[col(&header, "brood_stage_first_visit")], "'+A1");
    assert_eq!(row[col(&header, "lat")], "48.69012");

    let (header, rows, _) = csv_of(&app, "/exports/observations.csv", None).await;
    let row = rows
        .iter()
        .find(|r| r[col(&header, "obs_id")] == uid(961))
        .expect("observation");
    assert_eq!(row[col(&header, "wing_tag_code")], "'=1+1");

    let out = app.dir.path().join("snapshot-formulas");
    sauvbusard_server::snapshot::generate(&app.state.pool, &app.state.config, &out)
        .await
        .expect("snapshot");
    let (h, snap) = parse_csv(&std::fs::read(out.join("nests.csv")).expect("nests.csv"));
    let row = snap
        .iter()
        .find(|r| r[col(&h, "nest_id")] == uid(960))
        .expect("nest in snapshot");
    assert_eq!(row[col(&h, "brood_stage_first_visit")], "+A1");
}
