mod common;

use axum::http::{Method, StatusCode, header};
use common::{ALICE, TestApp};
use sauvbusard_server::exports::public::{CHICK_COLUMNS, NEST_COLUMNS, OBS_COLUMNS, VISIT_COLUMNS};
use sauvbusard_server::seed;
use serde_json::{Value, json};
use sha2::{Digest, Sha256};
use std::path::Path;

const SALT: &str = "test-salt-test-salt";

async fn qa_app(salt: &str) -> TestApp {
    let app = TestApp::with_args(&["--snapshot-salt", salt]).await;
    let doc = dataset();
    seed::run_in(
        &app.state,
        &doc,
        &std::path::Path::new(env!("CARGO_MANIFEST_DIR")).join("../qa/seed"),
    )
    .await
    .expect("seed");
    app
}

fn dataset() -> Value {
    let path = format!("{}/../qa/seed/dataset.json", env!("CARGO_MANIFEST_DIR"));
    serde_json::from_slice(&std::fs::read(path).expect("dataset")).expect("json")
}

async fn generate(app: &TestApp, out: &Path) -> Value {
    sauvbusard_server::snapshot::generate(&app.state.pool, &app.state.config, out)
        .await
        .expect("snapshot")
}

fn header_of(dir: &Path, name: &str) -> Vec<String> {
    let text = std::fs::read_to_string(dir.join(name)).expect("file");
    text.lines()
        .next()
        .expect("header")
        .split(',')
        .map(String::from)
        .collect()
}

fn web_columns(table: &str) -> Vec<String> {
    let path = format!(
        "{}/../web/src/lib/opendata/schema.ts",
        env!("CARGO_MANIFEST_DIR")
    );
    let src = std::fs::read_to_string(path).expect("schema.ts");
    let at = src.find(&format!("name: '{table}'")).expect("table");
    let rest = &src[at..];
    let start = rest.find("cols(").expect("cols") + 5;
    let spec = &rest[start..];
    let q1 = spec.find('\'').expect("quote") + 1;
    let q2 = q1 + spec[q1..].find('\'').expect("quote");
    spec[q1..q2]
        .split(',')
        .map(|c| c.trim().split(':').next().expect("name").to_string())
        .collect()
}

fn collect_strings(v: &Value, keys: &[&str], out: &mut Vec<String>) {
    match v {
        Value::Object(o) => {
            for (k, x) in o {
                match x {
                    Value::String(s) if keys.contains(&k.as_str()) && !s.is_empty() => {
                        out.push(s.clone())
                    }
                    _ => collect_strings(x, keys, out),
                }
            }
        }
        Value::Array(a) => a.iter().for_each(|x| collect_strings(x, keys, out)),
        _ => {}
    }
}

#[tokio::test]
async fn snapshot_lists_every_file_with_matching_hashes_and_columns() {
    let app = qa_app(SALT).await;
    let out = app.dir.path().join("snap");
    let manifest = generate(&app, &out).await;
    assert_eq!(manifest["schema_version"], 1);
    assert_eq!(manifest["access"], "members");
    assert!(manifest.get("licence").is_none());
    assert_eq!(manifest["attribution"], "Contributeurs SauvBusard");
    assert_eq!(manifest["blur_grid_m"], 5000);
    let on_disk: Value =
        serde_json::from_slice(&std::fs::read(out.join("manifest.json")).expect("manifest"))
            .expect("json");
    assert_eq!(on_disk, manifest);

    let names: Vec<&str> = manifest["files"]
        .as_array()
        .expect("files")
        .iter()
        .map(|f| f["name"].as_str().expect("name"))
        .collect();
    assert_eq!(
        names,
        [
            "observations.csv",
            "nests.csv",
            "nest_visits.csv",
            "chicks.csv",
            "departements.csv",
            "species.csv",
            "codes.csv",
            "observations.geojson",
            "sectors.geojson",
            "departements.geojson",
        ]
    );
    for f in manifest["files"].as_array().expect("files") {
        let bytes = std::fs::read(out.join(f["name"].as_str().expect("name"))).expect("file");
        assert_eq!(f["bytes"].as_u64(), Some(bytes.len() as u64));
        let sha: String = Sha256::digest(&bytes)
            .iter()
            .map(|b| format!("{b:02x}"))
            .collect();
        assert_eq!(f["sha256"], sha.as_str());
        let rows = if f["name"].as_str().expect("name").ends_with(".csv") {
            String::from_utf8(bytes).expect("utf8").lines().count() - 1
        } else {
            let doc: Value = serde_json::from_slice(&bytes).expect("geojson");
            doc["features"].as_array().expect("features").len()
        };
        assert_eq!(f["rows"].as_u64(), Some(rows as u64), "{}", f["name"]);
    }

    assert_eq!(header_of(&out, "observations.csv"), OBS_COLUMNS);
    assert_eq!(header_of(&out, "nests.csv"), NEST_COLUMNS);
    assert_eq!(header_of(&out, "nest_visits.csv"), VISIT_COLUMNS);
    assert_eq!(header_of(&out, "chicks.csv"), CHICK_COLUMNS);
    assert_eq!(
        header_of(&out, "departements.csv"),
        ["code", "name", "region_code", "region_name"]
    );
    assert_eq!(
        header_of(&out, "species.csv"),
        [
            "code",
            "national_code",
            "taxref_cd_nom",
            "scientific_name",
            "label_fr",
            "map_abbr"
        ]
    );
    assert_eq!(header_of(&out, "codes.csv"), ["list", "code", "label_fr"]);
    for (table, file) in [
        ("observations", "observations.csv"),
        ("nests", "nests.csv"),
        ("nest_visits", "nest_visits.csv"),
        ("chicks", "chicks.csv"),
        ("departements", "departements.csv"),
        ("species", "species.csv"),
        ("codes", "codes.csv"),
    ] {
        assert_eq!(
            header_of(&out, file),
            web_columns(table),
            "web schema {table}"
        );
    }

    let codes = std::fs::read_to_string(out.join("codes.csv")).expect("codes");
    for list in [
        "species",
        "sex",
        "breeding_index",
        "tag_status",
        "nest_status",
        "sheet_type",
        "nest_type",
        "habitat",
        "protection_method",
        "adult_identity",
        "chick_sex",
        "farmer_agreement",
    ] {
        assert!(
            codes.lines().any(|l| l.starts_with(&format!("{list},"))),
            "{list}"
        );
    }
    let deps: Value =
        serde_json::from_slice(&std::fs::read(out.join("departements.geojson")).expect("geo"))
            .expect("json");
    let props = deps["features"][0]["properties"]
        .as_object()
        .expect("props");
    assert_eq!(
        props.keys().collect::<Vec<_>>(),
        ["code", "name", "region_code"]
    );
    let sectors: Value =
        serde_json::from_slice(&std::fs::read(out.join("sectors.geojson")).expect("geo"))
            .expect("json");
    for f in sectors["features"].as_array().expect("features") {
        assert_eq!(
            f["properties"]
                .as_object()
                .expect("props")
                .keys()
                .collect::<Vec<_>>(),
            ["id", "name"]
        );
    }
}

#[tokio::test]
async fn snapshot_contains_no_personal_data_and_no_exact_nest_location() {
    let app = qa_app(SALT).await;
    let out = app.dir.path().join("snap");
    generate(&app, &out).await;
    let doc = dataset();

    let mut personal = Vec::new();
    collect_strings(
        &doc,
        &[
            "email",
            "pseudonym",
            "display_name",
            "password",
            "farmer_contact",
            "lieu_dit",
            "remarks",
            "notes",
            "failure_cause",
            "commune_insee",
            "local_code",
        ],
        &mut personal,
    );
    assert!(personal.len() > 20);
    let mut exact: Vec<String> = Vec::new();
    for n in doc["nests"].as_array().expect("nests") {
        exact.push(n["lat"].to_string());
        exact.push(n["lon"].to_string());
    }
    for o in doc["observations"].as_array().expect("obs") {
        if o["breeding_index"].as_i64().unwrap_or(0) >= 3 {
            exact.push(o["lat"].to_string());
            exact.push(o["lon"].to_string());
        }
    }
    let users: Vec<String> = doc["users"]
        .as_array()
        .expect("users")
        .iter()
        .map(|u| u["id"].as_str().expect("id").to_string())
        .collect();

    for entry in std::fs::read_dir(&out).expect("dir") {
        let path = entry.expect("entry").path();
        let name = path
            .file_name()
            .expect("name")
            .to_string_lossy()
            .to_string();
        let text = std::fs::read_to_string(&path).expect("text");
        if name == "manifest.json" {
            continue;
        }
        let static_geometry = ["departements.geojson", "sectors.geojson"].contains(&name.as_str());
        let coordinates = if static_geometry { &[][..] } else { &exact[..] };
        for needle in personal.iter().chain(coordinates).chain(&users) {
            assert!(!text.contains(needle.as_str()), "{name} leaks {needle}");
        }
        assert!(
            !text.contains("example.test")
                && !text.contains("author_id")
                && !text.contains("farmer_contact"),
            "{name}"
        );
        if name.ends_with(".csv") || name == "observations.geojson" {
            assert!(!regex_time(&text), "{name} contains a time of day");
        }
    }

    let nests = std::fs::read_to_string(out.join("nests.csv")).expect("nests");
    assert!(nests.lines().count() > 2);
    let observations = std::fs::read_to_string(out.join("observations.csv")).expect("obs");
    let header: Vec<&str> = observations.lines().next().expect("h").split(',').collect();
    let (pid, prec) = (
        header
            .iter()
            .position(|c| *c == "observer_pid")
            .expect("pid"),
        header
            .iter()
            .position(|c| *c == "location_precision")
            .expect("prec"),
    );
    for line in observations.lines().skip(1) {
        let cells: Vec<&str> = line.split(',').collect();
        assert!(cells[pid].len() == 12 && cells[pid].chars().all(|c| c.is_ascii_hexdigit()));
        assert!(["blurred", "rounded"].contains(&cells[prec]));
    }
}

fn regex_time(text: &str) -> bool {
    let b = text.as_bytes();
    b.windows(5).any(|w| {
        w[0].is_ascii_digit()
            && w[1].is_ascii_digit()
            && w[2] == b':'
            && w[3].is_ascii_digit()
            && w[4].is_ascii_digit()
    })
}

#[tokio::test]
async fn pseudonyms_are_stable_salted_and_empty_after_anonymisation() {
    let app = qa_app(SALT).await;
    let first = app.dir.path().join("a");
    let second = app.dir.path().join("b");
    generate(&app, &first).await;
    generate(&app, &second).await;
    assert_eq!(
        std::fs::read(first.join("observations.csv")).expect("a"),
        std::fs::read(second.join("observations.csv")).expect("b")
    );
    let other = qa_app("another-salt-another").await;
    let third = other.dir.path().join("c");
    generate(&other, &third).await;
    assert_ne!(
        std::fs::read(first.join("observations.csv")).expect("a"),
        std::fs::read(third.join("observations.csv")).expect("c")
    );

    let app = TestApp::with_args(&["--snapshot-salt", SALT]).await;
    app.seed().await;
    let (status, _) = app
        .post(
            "/observations",
            ALICE,
            common::obs(&common::uid(960), "2026-06-01T00:00:00.000Z"),
        )
        .await;
    assert_eq!(status, StatusCode::CREATED);
    let token = app.token(ALICE);
    let (status, _, _) = app
        .send(
            Method::DELETE,
            "/api/v1/me",
            Some(&token),
            Some(json!({ "password": common::PASSWORD, "observations": "anonymise", "immediate": true })),
        )
        .await;
    assert_eq!(status, StatusCode::NO_CONTENT);
    let out = app.dir.path().join("snap");
    generate(&app, &out).await;
    let text = std::fs::read_to_string(out.join("observations.csv")).expect("obs");
    let mut reader = csv::Reader::from_reader(text.as_bytes());
    let h = reader.headers().expect("h").clone();
    let pid = h.iter().position(|c| c == "observer_pid").expect("pid");
    let id = h.iter().position(|c| c == "obs_id").expect("id");
    let rows: Vec<csv::StringRecord> = reader.records().map(|r| r.expect("row")).collect();
    let anonymised = rows
        .iter()
        .find(|r| &r[id] == common::uid(960).as_str())
        .expect("row");
    assert_eq!(&anonymised[pid], "");
}

#[tokio::test]
async fn snapshot_requires_a_salt() {
    let app = TestApp::seeded().await;
    let out = app.dir.path().join("snap");
    let err = sauvbusard_server::snapshot::generate(&app.state.pool, &app.state.config, &out)
        .await
        .expect_err("no salt");
    assert!(err.contains("SNAPSHOT_SALT"));
    assert!(!out.join("manifest.json").exists());
}

#[tokio::test]
async fn snapshot_files_are_served_to_members_only() {
    let dir = tempfile::tempdir().expect("dir");
    let snap = dir.path().join("served");
    let args = [
        "--snapshot-salt",
        SALT,
        "--snapshot-dir",
        snap.to_str().expect("utf8"),
    ];
    let app = TestApp::with_args(&args).await;
    app.seed().await;
    let alice = app.token(ALICE);
    let member = Some(alice.as_str());

    let (status, _, _) = app
        .send_raw(Method::GET, "/snapshot/manifest.json", member, None)
        .await;
    assert_eq!(status, StatusCode::NOT_FOUND);

    generate(&app, &snap).await;
    let (status, headers, bytes) = app
        .send_raw(Method::GET, "/snapshot/manifest.json", member, None)
        .await;
    assert_eq!(status, StatusCode::OK);
    assert!(!headers.contains_key(header::ACCESS_CONTROL_ALLOW_ORIGIN));
    assert!(
        headers[header::CONTENT_TYPE]
            .to_str()
            .expect("ct")
            .starts_with("application/json")
    );
    let manifest: Value = serde_json::from_slice(&bytes).expect("json");
    for f in manifest["files"].as_array().expect("files") {
        let name = f["name"].as_str().expect("name");
        let (status, headers, body) = app
            .send_raw(Method::GET, &format!("/snapshot/{name}"), member, None)
            .await;
        assert_eq!(status, StatusCode::OK, "{name}");
        assert!(!headers.contains_key(header::ACCESS_CONTROL_ALLOW_ORIGIN));
        assert_eq!(body.len() as u64, f["bytes"].as_u64().expect("bytes"));
    }
    for bad in [
        "/snapshot/..%2Fmanifest.json",
        "/snapshot/secret.txt",
        "/snapshot/.observations.csv.tmp",
        "/snapshot/a/b",
    ] {
        let (status, _, _) = app.send_raw(Method::GET, bad, member, None).await;
        assert_eq!(status, StatusCode::NOT_FOUND, "{bad}");
        let (status, _, _) = app.send_raw(Method::GET, bad, None, None).await;
        assert_eq!(status, StatusCode::UNAUTHORIZED, "{bad}");
    }
    let (status, _, _) = app
        .send_raw(Method::GET, "/snapshot/manifest.json", None, None)
        .await;
    assert_eq!(status, StatusCode::UNAUTHORIZED);
}
