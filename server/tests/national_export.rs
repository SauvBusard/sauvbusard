mod common;

use axum::http::{Method, StatusCode, header};
use common::media::multipart;
use common::{ADMIN, ALICE, BOB, COORD, SECTOR, TestApp, nest, uid};
use sauvbusard_server::domain::reference;
use sauvbusard_server::exports::national::fill;
use sauvbusard_server::exports::national::fixture::{self, LISTS};
use sauvbusard_server::exports::national::xlsx::{
    Cell, Package, count_validations, merged_cells, read_sheet, split_ref,
};
use serde_json::{Value, json};
use std::collections::{BTreeMap, HashMap};
use std::io::{Cursor, Read};

const XLSX: &str = "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet";

struct Book {
    pkg: Package,
    paths: HashMap<String, String>,
    ss: Vec<String>,
}

impl Book {
    fn open(bytes: &[u8]) -> Book {
        let pkg = Package::open(bytes).expect("xlsx");
        let paths = pkg.sheets().expect("sheets").into_iter().collect();
        let ss = pkg.shared_strings().expect("sst");
        Book { pkg, paths, ss }
    }

    fn xml(&self, sheet: &str) -> String {
        self.pkg.text(&self.paths[sheet]).expect("sheet")
    }

    fn cells(&self, sheet: &str) -> BTreeMap<(u32, u32), (Option<String>, Cell)> {
        read_sheet(&self.xml(sheet), &self.ss)
            .into_iter()
            .map(|(k, v)| (k, (v.formula, v.value)))
            .collect()
    }

    fn value(&self, sheet: &str, r: &str) -> Cell {
        self.cells(sheet)
            .remove(&split_ref(r).expect("ref"))
            .map_or(Cell::Empty, |c| c.1)
    }

    fn formula(&self, sheet: &str, r: &str) -> Option<String> {
        self.cells(sheet)
            .remove(&split_ref(r).expect("ref"))
            .and_then(|c| c.0)
    }
}

fn text(s: &str) -> Cell {
    Cell::Text(s.to_string())
}

fn num(n: f64) -> Cell {
    Cell::Number(n)
}

async fn upload(app: &TestApp, token: &str, bytes: &[u8]) -> (StatusCode, Value) {
    let (ct, body) = multipart(&[], &[("file", bytes)]);
    let (s, _, b) = app
        .send_raw(
            Method::PUT,
            "/api/v1/admin/national-template",
            Some(token),
            Some((ct, body)),
        )
        .await;
    (s, serde_json::from_slice(&b).unwrap_or(Value::Null))
}

async fn export(app: &TestApp, user: &str, query: &str) -> (StatusCode, String, String, Vec<u8>) {
    let t = app.token(user);
    let (s, h, b) = app
        .send_raw(
            Method::GET,
            &format!("/api/v1/exports/nests.xlsx{query}"),
            Some(&t),
            None,
        )
        .await;
    let get = |k| {
        h.get(k)
            .and_then(|v| v.to_str().ok())
            .unwrap_or_default()
            .to_string()
    };
    (
        s,
        get(header::CONTENT_TYPE),
        get(header::CONTENT_DISPOSITION),
        b,
    )
}

fn code(b: &[u8]) -> String {
    serde_json::from_slice::<Value>(b).unwrap_or(Value::Null)["code"]
        .as_str()
        .unwrap_or_default()
        .to_string()
}

async fn with_template() -> TestApp {
    let app = seeded().await;
    let (s, v) = upload(&app, &app.token(ADMIN), &fixture::workbook()).await;
    assert_eq!(s, StatusCode::CREATED, "{v}");
    app
}

fn full_nest(id: &str) -> Value {
    let mut n = nest(id, "2026-05-02T08:00:00.000Z");
    let extra = json!({
        "local_code": "LOC-7",
        "commune_insee": "54395",
        "lieu_dit": "Les Prés fictifs",
        "lat": 48.690123,
        "lon": 6.182346,
        "pair_found_on": "2026-05-01",
        "nest_found_on": "2026-05-03",
        "first_visit_on": "2026-05-05",
        "laying_estimated_on": "2026-05-04",
        "harvest_on": "2026-07-10",
        "harvest_precision": "before",
        "brood_stage_first_visit": "3 œufs",
        "drone_used": true,
        "drone_flights": 2,
        "eggs_count": 4,
        "laying_code": "OBS",
        "eggs_unhatched": 1,
        "chicks_max": 3,
        "chicks_dead_in_nest": 0,
        "chicks_missing": 1,
        "chicks_ringed": 2,
        "fledged_before_harvest": 1,
        "fledged_after_harvest": 1,
        "fledged_ringed": 2,
        "dead_after_fledging": 0,
        "failure_cause": "",
        "habitat": "JAC",
        "protection_method": "CAG",
        "stakes": true,
        "protection_installed_on": "2026-06-01",
        "protection_removed_on": "2026-07-20",
        "protection_moves": [12, 30],
        "female_identity": "tagged_read",
        "female_tag_code": "R12",
        "female_ring": "FR-123",
        "female_melanistic": true,
        "male_identity": "not_ringed",
        "nest_type": "host",
        "farmer_contact": "Camille Exemple, camille@example.test",
        "farmer_contacted_on": "2026-05-06",
        "remarks": "Remarque fictive",
    });
    for (k, v) in extra.as_object().expect("object") {
        n[k] = v.clone();
    }
    n
}

#[tokio::test]
async fn template_upload_requires_an_admin_session_and_the_national_sheets() {
    let app = seeded().await;
    let wb = fixture::workbook();
    let (s, v) = upload(&app, &app.token(ALICE), &wb).await;
    assert_eq!(
        (s, v["code"].as_str()),
        (StatusCode::FORBIDDEN, Some("forbidden"))
    );
    let (s, v) = upload(&app, &app.token_without_mfa(ADMIN), &wb).await;
    assert_eq!(
        (s, v["code"].as_str()),
        (StatusCode::FORBIDDEN, Some("mfa_enrolment_required"))
    );
    let admin = app.token(ADMIN);
    let (s, v) = upload(&app, &admin, b"not a workbook").await;
    assert_eq!(s, StatusCode::UNPROCESSABLE_ENTITY);
    assert_eq!(v["code"], "national_template_invalid");

    let mut pkg = Package::open(&wb).expect("fixture");
    let wbx = pkg.text("xl/workbook.xml").expect("wb");
    pkg.set(
        "xl/workbook.xml",
        wbx.replace("name=\"fiche_nid_N7\"", "name=\"autre\"")
            .replace("name=\"Commune\"", "name=\"Communes\"")
            .into_bytes(),
    );
    let (s, v) = upload(&app, &admin, &pkg.write().expect("zip")).await;
    assert_eq!(s, StatusCode::UNPROCESSABLE_ENTITY);
    assert_eq!(v["code"], "national_template_invalid");
    let detail = v["detail"].as_str().unwrap_or_default();
    assert!(
        detail.contains("Commune") && detail.contains("fiche_nid_N7"),
        "{detail}"
    );
    assert_eq!(
        app.count("SELECT COUNT(*) FROM national_templates").await,
        0
    );

    let (s, v) = upload(&app, &admin, &wb).await;
    assert_eq!(s, StatusCode::CREATED, "{v}");
    assert_eq!(
        (v["version"].as_i64(), v["template_year"].as_i64()),
        (Some(1), Some(2026))
    );
    let (s, _) = upload(&app, &admin, &wb).await;
    assert_eq!(s, StatusCode::CREATED);
    let (s, list) = app.get("/admin/national-template", ADMIN).await;
    assert_eq!(s, StatusCode::OK);
    assert_eq!(list["current"]["version"], 2);
    assert_eq!(list["versions"].as_array().map(Vec::len), Some(2));
    assert_eq!(list["versions"][1]["uploaded_by_pseudonym"], "admin_test");
    let (s, cur) = app.get("/exports/national-template", COORD).await;
    assert_eq!((s, cur["version"].as_i64()), (StatusCode::OK, Some(2)));
    assert_eq!(
        app.count(&format!(
            "SELECT COUNT(*) FROM national_templates WHERE uploaded_by = '{ADMIN}'"
        ))
        .await,
        2
    );

    let big = vec![0u8; sauvbusard_server::exports::national::TEMPLATE_MAX_BYTES + 1];
    let (s, _) = upload(&app, &admin, &big).await;
    assert_eq!(s, StatusCode::PAYLOAD_TOO_LARGE);
}

#[tokio::test]
async fn export_is_reserved_to_data_managers_and_needs_a_template() {
    let app = seeded().await;
    let (s, v) = app.get("/exports/national-template", COORD).await;
    assert_eq!(
        (s, v["code"].as_str()),
        (StatusCode::NOT_FOUND, Some("national_template_missing"))
    );
    let (s, _, _, b) = export(&app, COORD, "?season=2026").await;
    assert_eq!(
        (s, code(&b)),
        (StatusCode::CONFLICT, "national_template_missing".into())
    );
    let (s, v) = app.get("/exports/national-template", ALICE).await;
    assert_eq!(
        (s, v["code"].as_str()),
        (StatusCode::FORBIDDEN, Some("national_export_forbidden"))
    );

    let (s, _) = upload(&app, &app.token(ADMIN), &fixture::workbook()).await;
    assert_eq!(s, StatusCode::CREATED);
    let (s, _, _, b) = export(&app, ALICE, "?season=2026").await;
    assert_eq!(
        (s, code(&b)),
        (StatusCode::FORBIDDEN, "national_export_forbidden".into())
    );
    let t = app.token_without_mfa(ADMIN);
    let (s, _, b) = app
        .send_raw(Method::GET, "/api/v1/exports/nests.xlsx", Some(&t), None)
        .await;
    assert_eq!(
        (s, code(&b)),
        (StatusCode::FORBIDDEN, "mfa_enrolment_required".into())
    );
    let (s, ct, cd, b) = export(&app, COORD, "?season=2026").await;
    assert_eq!(s, StatusCode::OK, "{}", String::from_utf8_lossy(&b));
    assert_eq!(ct, XLSX);
    assert_eq!(cd, "attachment; filename=\"nids_2026.xlsx\"");
    assert!(b.starts_with(b"PK"));
    let (s, _, _, _) = export(&app, ADMIN, "?season=2026&scope=all").await;
    assert_eq!(s, StatusCode::OK);

    let (s, _, _, b) = export(&app, COORD, "?season=2019").await;
    assert_eq!(
        (s, code(&b)),
        (StatusCode::NOT_FOUND, "national_export_empty".into())
    );
    let (s, _, _, _) = export(&app, COORD, "?scope=sector").await;
    assert_eq!(s, StatusCode::UNPROCESSABLE_ENTITY);
    let (s, _, _, _) = export(&app, COORD, "?scope=mine").await;
    assert_eq!(s, StatusCode::UNPROCESSABLE_ENTITY);
    let (s, _, _, _) = export(
        &app,
        COORD,
        &format!("?scope=sector&sector_id={}", uid(999)),
    )
    .await;
    assert_eq!(s, StatusCode::NOT_FOUND);
    assert_eq!(
        app.count("SELECT COUNT(*) FROM access_audit WHERE entity_type = 'export' AND entity_id LIKE 'exports/nests.xlsx?%'")
            .await,
        2
    );
}

#[tokio::test]
async fn fills_the_fiche_and_keeps_formulas_styles_merges_and_validations() {
    let app = with_template().await;
    let (s, _, v) = app
        .send(
            Method::PATCH,
            "/api/v1/me",
            Some(&app.token(ALICE)),
            Some(json!({"national_volunteer_id": "9001"})),
        )
        .await;
    assert_eq!(
        (s, v["national_volunteer_id"].as_str()),
        (StatusCode::OK, Some("9001"))
    );
    let (s, _, _) = app
        .send(
            Method::PATCH,
            "/api/v1/me",
            Some(&app.token(ALICE)),
            Some(json!({"national_volunteer_id": "90a1"})),
        )
        .await;
    assert_eq!(s, StatusCode::UNPROCESSABLE_ENTITY);
    let (s, u) = app
        .put(
            &format!("/admin/users/{COORD}/national-volunteer-id"),
            ADMIN,
            json!({"national_volunteer_id": "9002"}),
        )
        .await;
    assert_eq!(
        (s, u["national_volunteer_id"].as_str()),
        (StatusCode::OK, Some("9002"))
    );
    let (s, _) = app
        .put(
            &format!("/admin/users/{COORD}/national-volunteer-id"),
            ALICE,
            json!({"national_volunteer_id": "1"}),
        )
        .await;
    assert_eq!(s, StatusCode::FORBIDDEN);

    sqlx::query("UPDATE nests SET season_year = 2025 WHERE id = ?")
        .bind(common::NEST)
        .execute(&app.state.pool)
        .await
        .expect("move seed nest");
    let id = uid(7001);
    let (s, v) = app.post("/nests", ALICE, full_nest(&id)).await;
    assert_eq!(s, StatusCode::CREATED, "{v}");
    for (n, (ring, sex, day)) in [
        ("FR-2", "female_probable", "2026-06-21"),
        ("FR-1", "male", "2026-06-20"),
    ]
    .iter()
    .enumerate()
    {
        let cid = uid(7100 + n as u32);
        let (s, v) = app
            .post(
                &format!("/nests/{id}/chicks"),
                ALICE,
                json!({"id": cid, "nest_id": id, "created_at": "2026-06-20T10:00:00Z", "updated_at": "2026-06-20T10:00:00Z",
                       "ring_number": ring, "weight_g": 300, "sex": sex, "wing_mm": 155, "ringed_on": day}),
            )
            .await;
        assert_eq!(s, StatusCode::CREATED, "{v}");
    }

    let template = Book::open(&fixture::workbook());
    let (s, _, _, b) = export(
        &app,
        COORD,
        &format!("?season=2026&scope=sector&sector_id={SECTOR}"),
    )
    .await;
    assert_eq!(s, StatusCode::OK, "{}", String::from_utf8_lossy(&b));
    let book = Book::open(&b);
    let f = "fiche_nid_N1";
    assert_eq!(book.value("Données", "Q32"), num(2026.0));
    let expected = [
        ("C2", text("N°: 1")),
        ("F2", text("Busard Cendré")),
        ("K2", text("GRAND EST")),
        ("C4", text("MEURTHE ET MOSELLE")),
        ("L4", num(9001.0)),
        ("J4", text("LOC-7")),
        ("C5", text("NANCY")),
        ("C6", text("Les Prés fictifs")),
        ("J6", num(48.69012)),
        ("J7", num(6.18235)),
        ("E9", text("Nid avec poussin (s)")),
        ("D11", num(46143.0)),
        ("D12", num(46145.0)),
        ("D13", num(46147.0)),
        ("G11", text("Jachère\u{a0}")),
        ("J13", text("3 œufs")),
        ("L11", text("OUI")),
        ("L12", num(2.0)),
        ("A16", text("NID")),
        ("B16", text("Accueil")),
        ("D16", text("Cage sans fond")),
        ("H16", text("OUI")),
        ("J16", num(46174.0)),
        ("K16", num(46223.0)),
        ("D19", num(12.0)),
        ("E19", num(30.0)),
        ("F19", Cell::Empty),
        ("D21", num(4.0)),
        ("E21", text("OBS")),
        ("I21", Cell::Empty),
        ("D22", num(1.0)),
        ("I22", num(2.0)),
        ("D23", num(3.0)),
        ("D24", num(0.0)),
        ("I24", num(2.0)),
        ("D25", num(1.0)),
        ("I25", num(0.0)),
        ("D27", num(1.0)),
        ("D28", num(46213.0)),
        ("E28", text("Avant")),
        ("D29", num(1.0)),
        ("H28", text("marqué lu")),
        ("J28", text("R12")),
        ("K28", text("FR-123")),
        ("L28", text("OUI")),
        ("H29", text("non_bagué")),
        ("L29", text("NON")),
        ("E31", num(9001.0)),
        ("J31", num(9002.0)),
        ("A34", text("FR-1")),
        ("C34", text("Mâle")),
        ("F34", num(46193.0)),
        ("A35", text("FR-2")),
        ("B35", num(300.0)),
        ("C35", text("Femelle?")),
        ("D35", num(155.0)),
        ("A42", text("Remarque fictive")),
        ("C75", text("Camille Exemple, camille@example.test")),
        ("C78", num(46148.0)),
    ];
    for (r, want) in expected {
        assert_eq!(book.value(f, r), want, "{f}!{r}");
    }
    for (sheet, r) in [
        (f, "I2"),
        (f, "D9"),
        (f, "G16"),
        (f, "U21"),
        (f, "U22"),
        (f, "F31"),
        ("GEPB", "B2"),
    ] {
        assert_eq!(
            book.formula(sheet, r),
            template.formula(sheet, r),
            "{sheet}!{r}"
        );
        assert!(book.formula(sheet, r).is_some(), "{sheet}!{r}");
    }
    for k in 1..=30 {
        let s = fill::fiche(k);
        let (a, b2) = (template.xml(&s), book.xml(&s));
        assert_eq!(count_validations(&b2), count_validations(&a), "{s}");
        assert_eq!(count_validations(&b2), 5, "{s}");
        assert_eq!(merged_cells(&b2), merged_cells(&a), "{s}");
    }
    assert!(
        book.xml(f).contains("<c r=\"D11\" s=\"1\">"),
        "date style kept"
    );
    assert_eq!(template.formula("fiche_nid_N2", "I2"), None);
    assert_eq!(book.value("fiche_nid_N2", "I2"), num(2026.0));
    for name in ["Feuil1", "intervenants", "Commune", "Département", "GEPB"] {
        assert_eq!(book.xml(name), template.xml(name), "{name} untouched");
    }
    let wb = book.pkg.text("xl/workbook.xml").expect("wb");
    assert!(wb.contains("fullCalcOnLoad=\"1\""));
    assert!(book.pkg.part("xl/calcChain.xml").is_none());
    assert!(
        !book
            .pkg
            .text("[Content_Types].xml")
            .expect("ct")
            .contains("calcChain")
    );
    assert!(
        !book
            .pkg
            .text("xl/_rels/workbook.xml.rels")
            .expect("rels")
            .contains("calcChain")
    );

    let r = "bordereaux_de_nid";
    assert_eq!(book.value(r, "A5"), text("N°: 1"));
    assert_eq!(book.value(r, "D5"), text("Secteur fictif Nancy"));
    assert_eq!(book.value(r, "E5"), text("Secteur fictif Nancy"));
    assert_eq!(book.value(r, "AG5"), num(46146.0));
    for (c, want) in [
        ("B5", text("Busard Cendré")),
        ("C5", num(2026.0)),
        ("O5", text("LOC-7")),
        ("P5", num(48.69012)),
        ("R5", text("NANCY")),
        ("AY5", num(46143.0)),
    ] {
        assert_eq!(book.value(r, c), want, "{r}!{c}");
        assert_eq!(
            book.formula(r, c),
            template.formula(r, c),
            "{r}!{c} formula"
        );
    }
    assert_eq!(book.formula(r, "AP6"), template.formula(r, "AP6"));
    assert_eq!(book.value(r, "D6"), Cell::Empty);
}

#[tokio::test]
async fn farmer_contact_is_blank_for_a_manager_without_rights_on_the_nest() {
    let app = with_template().await;
    let mut outside = full_nest(&uid(7201));
    outside["lat"] = Value::from(48.17234);
    outside["lon"] = Value::from(6.45123);
    let (s, v) = app.post("/nests", ALICE, outside).await;
    assert_eq!(s, StatusCode::CREATED, "{v}");
    let (s, v) = app.get(&format!("/nests/{}", uid(7201)), COORD).await;
    assert_eq!(s, StatusCode::OK);
    assert_eq!(v["sector_id"], Value::Null);

    let rank_of = |book: &Book| {
        (1..=30)
            .find(|k| book.value(&fill::fiche(*k), "J4") == text("LOC-7"))
            .expect("nest exported")
    };
    let (s, _, _, b) = export(&app, COORD, "?season=2026").await;
    assert_eq!(s, StatusCode::OK);
    let book = Book::open(&b);
    let k = rank_of(&book);
    assert_eq!(book.value(&fill::fiche(k), "C75"), Cell::Empty);
    assert_eq!(book.value(&fill::fiche(k), "C78"), num(46148.0));
    assert_eq!(book.value(&fill::fiche(k), "J6"), num(48.17234));
    let (s, _, _, b) = export(&app, ADMIN, "?season=2026").await;
    assert_eq!(s, StatusCode::OK);
    let book = Book::open(&b);
    assert_eq!(
        book.value(&fill::fiche(rank_of(&book)), "C75"),
        text("Camille Exemple, camille@example.test")
    );
}

#[tokio::test]
async fn more_than_thirty_nests_give_a_zip_of_continuously_numbered_workbooks() {
    let app = with_template().await;
    for i in 0..34u32 {
        let mut n = nest(
            &uid(8000 + i),
            &format!("2026-05-{:02}T08:00:00.000Z", 1 + i % 28),
        );
        n["local_code"] = Value::from(format!("Z{i:02}"));
        let (s, v) = app.post("/nests", ALICE, n).await;
        assert_eq!(s, StatusCode::CREATED, "{v}");
    }
    let (s, ct, cd, b) = export(&app, COORD, "?season=2026").await;
    assert_eq!(s, StatusCode::OK);
    assert_eq!(ct, "application/zip");
    assert_eq!(cd, "attachment; filename=\"nids_2026.zip\"");
    let mut zip = zip::ZipArchive::new(Cursor::new(b)).expect("zip");
    let names: Vec<String> = zip
        .file_names()
        .map(|n| n.expect("name").to_string())
        .collect();
    assert_eq!(names, ["nids_2026_1.xlsx", "nids_2026_2.xlsx"]);
    let mut read = |name: &str| {
        let mut f = zip.by_name(name).expect("entry");
        let mut buf = Vec::new();
        f.read_to_end(&mut buf).expect("read");
        Book::open(&buf)
    };
    let first = read("nids_2026_1.xlsx");
    let second = read("nids_2026_2.xlsx");
    assert_eq!(first.value("fiche_nid_N30", "C2"), text("N°: 30"));
    assert_eq!(second.value("fiche_nid_N1", "C2"), text("N°: 31"));
    assert_eq!(second.value("bordereaux_de_nid", "A5"), text("N°: 31"));
    assert_eq!(second.value("bordereaux_de_nid", "A34"), text("N°: 60"));
    assert_eq!(second.value("fiche_nid_N5", "F2"), text("Busard Cendré"));
    assert_eq!(
        second.value("fiche_nid_N6", "F2"),
        text(""),
        "unused fiche keeps the template cell"
    );
    let mut codes: Vec<String> = Vec::new();
    for book in [&first, &second] {
        for k in 1..=30 {
            if let Cell::Text(t) = book.value(&fill::fiche(k), "J4")
                && t.starts_with('Z')
            {
                codes.push(t);
            }
        }
    }
    codes.sort();
    codes.dedup();
    assert_eq!(codes.len(), 34);
}

#[tokio::test]
async fn field_days_go_to_the_first_workbook_of_a_zip_only() {
    let app = with_template().await;
    for i in 0..31u32 {
        let (s, v) = app
            .post(
                "/nests",
                ALICE,
                nest(&uid(8100 + i), "2026-05-02T08:00:00.000Z"),
            )
            .await;
        assert_eq!(s, StatusCode::CREATED, "{v}");
    }
    add_day(
        &app,
        ALICE,
        field_day(90, "2026-06-10", 80, Some(360), "car", Some(SECTOR), ""),
    )
    .await;
    let (s, _, _, b) = export(&app, ADMIN, "?season=2026").await;
    assert_eq!(s, StatusCode::OK);
    let mut zip = zip::ZipArchive::new(Cursor::new(b)).expect("zip");
    let mut read = |name: &str| {
        let mut f = zip.by_name(name).expect("entry");
        let mut buf = Vec::new();
        f.read_to_end(&mut buf).expect("read");
        Book::open(&buf)
    };
    let first = read("nids_2026_1.xlsx");
    let second = read("nids_2026_2.xlsx");
    let template = Book::open(&fixture::workbook());
    assert_eq!(first.value("km", "D18"), num(80.0));
    for name in EFFORT_SHEETS {
        assert_eq!(
            second.xml(name),
            template.xml(name),
            "{name} only in the first workbook"
        );
    }
}

fn field_day(
    n: u32,
    day: &str,
    km: i64,
    minutes: Option<i64>,
    mode: &str,
    sector: Option<&str>,
    notes: &str,
) -> Value {
    json!({
        "id": uid(9500 + n),
        "created_at": "2026-06-01T10:00:00.000Z",
        "updated_at": "2026-06-01T10:00:00.000Z",
        "day": day,
        "km": km,
        "duration_min": minutes,
        "mode": mode,
        "sector_id": sector,
        "notes": notes,
    })
}

async fn add_day(app: &TestApp, user: &str, body: Value) {
    let (s, v) = app.post("/field-days", user, body).await;
    assert_eq!(s, StatusCode::CREATED, "{v}");
}

const EFFORT_SHEETS: [&str; 3] = ["km", "Synthèse_action", "Résumé_mission_rapace"];

#[tokio::test]
async fn field_days_fill_the_km_synthesis_and_summary_sheets() {
    let app = with_template().await;
    let (s, v) = app.post("/nests", ALICE, full_nest(&uid(7401))).await;
    assert_eq!(s, StatusCode::CREATED, "{v}");

    let (s, _, _, b) = export(&app, ADMIN, "?season=2026").await;
    assert_eq!(s, StatusCode::OK);
    let template = Book::open(&fixture::workbook());
    let book = Book::open(&b);
    for name in EFFORT_SHEETS {
        assert_eq!(
            book.xml(name),
            template.xml(name),
            "{name} untouched without field days"
        );
    }

    let (s, v) = app
        .put(
            &format!("/admin/users/{ADMIN}/staff"),
            ADMIN,
            json!({ "staff": true }),
        )
        .await;
    assert_eq!(s, StatusCode::OK, "{v}");
    add_day(
        &app,
        ALICE,
        field_day(
            1,
            "2026-06-10",
            80,
            Some(360),
            "car",
            Some(SECTOR),
            "Prospection fictive nord",
        ),
    )
    .await;
    add_day(
        &app,
        ALICE,
        field_day(
            2,
            "2026-06-11",
            40,
            Some(240),
            "carpool_passenger",
            Some(SECTOR),
            "",
        ),
    )
    .await;
    add_day(
        &app,
        BOB,
        field_day(
            3,
            "2026-06-12",
            15,
            None,
            "bike",
            None,
            "Note fictive hors secteur",
        ),
    )
    .await;
    add_day(
        &app,
        ADMIN,
        field_day(4, "2026-05-20", 120, Some(480), "car", None, ""),
    )
    .await;
    add_day(
        &app,
        ALICE,
        field_day(5, "2025-06-10", 99, Some(60), "car", Some(SECTOR), ""),
    )
    .await;
    add_day(
        &app,
        ALICE,
        field_day(6, "2026-06-13", 77, Some(60), "car", Some(SECTOR), ""),
    )
    .await;
    assert_eq!(
        app.delete(&format!("/field-days/{}", uid(9506)), ALICE)
            .await,
        StatusCode::NO_CONTENT
    );

    let (s, _, _, b) = export(&app, ADMIN, "?season=2026").await;
    assert_eq!(s, StatusCode::OK);
    let book = Book::open(&b);
    let km = "km";
    for (r, want) in [
        ("A18", num(46183.0)),
        ("B18", text("alice_test : Prospection fictive nord")),
        ("C18", num(6.0)),
        ("D18", num(80.0)),
        ("A19", num(46184.0)),
        (
            "B19",
            text("alice_test : Prospection busards (covoiturage, passager)"),
        ),
        ("C19", num(4.0)),
        ("D19", num(0.0)),
        ("A20", num(46185.0)),
        ("B20", text("bob_test : Note fictive hors secteur")),
        ("C20", Cell::Empty),
        ("D20", num(15.0)),
        ("A21", text("")),
        ("B21", Cell::Empty),
        ("C62", num(10.0)),
        ("D62", num(95.0)),
    ] {
        assert_eq!(book.value(km, r), want, "{km}!{r}");
    }
    for r in ["B5", "C62", "D62", "E62"] {
        assert_eq!(book.formula(km, r), template.formula(km, r), "{km}!{r}");
        assert!(book.formula(km, r).is_some(), "{km}!{r}");
    }
    assert!(
        book.xml(km).contains("<c r=\"A18\" s=\"1\">"),
        "date style kept"
    );
    assert_eq!(merged_cells(&book.xml(km)), merged_cells(&template.xml(km)));

    let sy = "Synthèse_action";
    assert_eq!(book.value(sy, "C10"), num(10.0));
    assert_eq!(book.value(sy, "D10"), num(95.0));
    for r in ["C4", "C10", "D10", "E10", "E1"] {
        assert_eq!(book.formula(sy, r), template.formula(sy, r), "{sy}!{r}");
    }

    let rs = "Résumé_mission_rapace";
    for (r, want) in [
        ("M9", num(2.0)),
        ("M10", num(1.0)),
        ("M11", num(3.0)),
        ("R9", num(1.3)),
        ("R10", num(1.0)),
        ("R11", num(2.3)),
        ("R14", num(215.0)),
    ] {
        assert_eq!(book.value(rs, r), want, "{rs}!{r}");
    }
    for r in ["M11", "R11", "S5"] {
        assert_eq!(book.formula(rs, r), template.formula(rs, r), "{rs}!{r}");
    }
    for name in ["Feuil1", "intervenants", "Commune", "Département", "GEPB"] {
        assert_eq!(book.xml(name), template.xml(name), "{name} untouched");
    }

    let (s, _, _, b) = export(
        &app,
        COORD,
        &format!("?season=2026&scope=sector&sector_id={SECTOR}"),
    )
    .await;
    assert_eq!(s, StatusCode::OK);
    let book = Book::open(&b);
    assert_eq!(
        book.value(km, "B18"),
        text("alice_test : Prospection fictive nord")
    );
    assert_eq!(
        book.value(km, "B20"),
        Cell::Empty,
        "days outside the sector are left out"
    );
    assert_eq!(book.value(km, "D62"), num(80.0));
    assert_eq!(book.value(rs, "M10"), num(0.0));

    let (s, _, _, b) = export(&app, COORD, "?season=2026").await;
    assert_eq!(s, StatusCode::OK);
    let book = Book::open(&b);
    assert_eq!(
        book.value(km, "B20"),
        text("bob_test : Prospection busards"),
        "notes of a day the manager cannot see stay out"
    );
}

#[tokio::test]
async fn more_than_44_volunteer_days_are_grouped_by_month_in_the_km_sheet() {
    let app = with_template().await;
    let (s, v) = app.post("/nests", ALICE, full_nest(&uid(7402))).await;
    assert_eq!(s, StatusCode::CREATED, "{v}");
    for i in 0..45u32 {
        let user = if i % 2 == 0 { ALICE } else { BOB };
        let day = format!("2026-{:02}-{:02}", 5 + i / 28, 1 + i % 28);
        add_day(
            &app,
            user,
            field_day(10 + i, &day, 10, Some(90), "car", None, ""),
        )
        .await;
    }
    let (s, _, _, b) = export(&app, ADMIN, "?season=2026").await;
    assert_eq!(s, StatusCode::OK);
    let book = Book::open(&b);
    let km = "km";
    assert_eq!(book.value(km, "A18"), num(46143.0));
    assert_eq!(
        book.value(km, "B18"),
        text("Prospection busards, mai 2026 : 28 journée(s), 2 bénévole(s)")
    );
    assert_eq!(book.value(km, "C18"), num(42.0));
    assert_eq!(book.value(km, "D18"), num(280.0));
    assert_eq!(
        book.value(km, "B19"),
        text("Prospection busards, juin 2026 : 17 journée(s), 2 bénévole(s)")
    );
    assert_eq!(book.value(km, "B20"), Cell::Empty);
    assert_eq!(book.value(km, "C62"), num(67.5));
    assert_eq!(book.value(km, "D62"), num(450.0));
}

#[test]
fn every_code_has_a_value_listed_in_the_template() {
    let book = Book::open(&fixture::workbook());
    let cells = book.cells("Données");
    let list = |name: &str| -> Vec<String> {
        let range = LISTS.iter().find(|(n, _)| *n == name).expect("list").1;
        let (a, b) = range.split_once(':').expect("range");
        let ((r1, c), (r2, _)) = (split_ref(a).expect("a"), split_ref(b).expect("b"));
        (r1..=r2)
            .filter_map(|r| match cells.get(&(r, c)) {
                Some((_, Cell::Text(t))) => Some(t.clone()),
                _ => None,
            })
            .collect()
    };
    let check = |name: &str, codes: Vec<&str>, f: fn(&str) -> Option<&'static str>| {
        let allowed = list(name);
        for c in codes {
            let v = f(c).unwrap_or_else(|| panic!("{name}: no national value for {c}"));
            assert!(
                allowed.iter().any(|a| a == v),
                "{name}: {v:?} not in template list"
            );
        }
    };
    let codes = |c: reference::Codes| c.iter().map(|(k, _)| *k).collect::<Vec<_>>();
    let species: Vec<&str> = codes(reference::SPECIES)
        .into_iter()
        .filter(|c| *c != "unknown")
        .collect();
    assert_eq!(fill::species("unknown"), None);
    check("species", species, fill::species);
    check("nest_type", codes(reference::NEST_TYPES), fill::nest_type);
    check("habitat", codes(reference::HABITATS), fill::habitat);
    check(
        "protection",
        codes(reference::PROTECTION_METHODS),
        fill::protection,
    );
    check(
        "identity",
        codes(reference::ADULT_IDENTITIES),
        fill::adult_identity,
    );
    check("chick_sex", codes(reference::CHICK_SEXES), fill::chick_sex);
    check(
        "precision",
        codes(reference::DATE_PRECISIONS),
        fill::harvest_precision,
    );
    let sheet = list("sheet_type");
    assert!(
        codes(reference::SHEET_TYPES)
            .iter()
            .all(|c| sheet.iter().any(|s| s == c))
    );
    let laying = list("laying");
    assert!(
        codes(reference::LAYING_CODES)
            .iter()
            .all(|c| laying.iter().any(|s| s == c))
    );
    let yn = list("yes_no");
    assert!(
        [fill::yes_no(true), fill::yes_no(false)]
            .iter()
            .all(|c| yn.iter().any(|s| s == c))
    );
    let idx = list("index");
    for (i, _) in reference::BREEDING_INDICES.iter().filter(|(i, _)| *i >= 1) {
        let v = fill::breeding_index(*i).expect("index label");
        assert!(idx.iter().any(|a| a == v), "{v}");
    }
}

#[tokio::test]
#[ignore = "needs the official workbook, never committed: NATIONAL_TEMPLATE=<file.xlsx> NATIONAL_EXPORT_OUT=<file.xlsx>"]
async fn official_template_round_trip() {
    let (Ok(path), Ok(out)) = (
        std::env::var("NATIONAL_TEMPLATE"),
        std::env::var("NATIONAL_EXPORT_OUT"),
    ) else {
        return;
    };
    let bytes = std::fs::read(path).expect("template");
    let app = seeded().await;
    let (s, v) = upload(&app, &app.token(ADMIN), &bytes).await;
    assert_eq!(s, StatusCode::CREATED, "{v}");
    let (s, _, _, b) = export(&app, ADMIN, "?season=2026").await;
    assert!(s == StatusCode::OK || s == StatusCode::NOT_FOUND);
    for (i, insee) in ["54395", "55029", "88160"].iter().enumerate() {
        let mut n = full_nest(&uid(7300 + i as u32));
        n["commune_insee"] = Value::from(*insee);
        n["local_code"] = Value::from(format!("LOC-{i}"));
        let (s, v) = app.post("/nests", ALICE, n).await;
        assert_eq!(s, StatusCode::CREATED, "{v}");
    }
    drop(b);
    add_day(
        &app,
        ALICE,
        field_day(
            1,
            "2026-06-10",
            80,
            Some(360),
            "car",
            Some(SECTOR),
            "Prospection fictive nord",
        ),
    )
    .await;
    add_day(
        &app,
        BOB,
        field_day(
            2,
            "2026-06-11",
            40,
            Some(240),
            "carpool_passenger",
            None,
            "",
        ),
    )
    .await;
    let (s, _, _, b) = export(&app, ADMIN, "?season=2026").await;
    assert_eq!(s, StatusCode::OK);
    std::fs::write(out, &b).expect("write");
    let tpl = Book::open(&bytes);
    let book = Book::open(&b);
    let patched: Vec<String> = fill::required_sheets()
        .into_iter()
        .chain(EFFORT_SHEETS.iter().map(|s| s.to_string()))
        .collect();
    for name in tpl.paths.keys().filter(|n| !patched.contains(n)) {
        assert!(book.xml(name) == tpl.xml(name), "{name} untouched");
    }
    assert_eq!(book.value("km", "D18"), num(80.0));
    assert_eq!(book.value("km", "D62"), num(80.0));
    assert_eq!(book.value("Synthèse_action", "C10"), num(10.0));
    assert_eq!(book.value("Résumé_mission_rapace", "M9"), num(2.0));
    for (sheet, r) in [
        ("km", "C62"),
        ("km", "B5"),
        ("Synthèse_action", "C10"),
        ("Synthèse_action", "C4"),
        ("Résumé_mission_rapace", "R11"),
    ] {
        assert!(book.formula(sheet, r).is_some(), "{sheet}!{r}");
        assert_eq!(book.formula(sheet, r), tpl.formula(sheet, r), "{sheet}!{r}");
    }
    let data = tpl.cells("Données");
    let in_list = |range: &str, v: &str| {
        let (a, z) = range.split_once(':').expect("range");
        let ((r1, c), (r2, _)) = (split_ref(a).expect("a"), split_ref(z).expect("z"));
        (r1..=r2).any(|r| matches!(data.get(&(r, c)), Some((_, Cell::Text(t))) if t == v))
    };
    let codes = |c: reference::Codes| c.iter().map(|(k, _)| *k).collect::<Vec<_>>();
    for (range, f, cs) in [
        (
            "Q37:Q41",
            fill::species as fn(&str) -> Option<&'static str>,
            codes(reference::SPECIES),
        ),
        ("F34:F38", fill::nest_type, codes(reference::NEST_TYPES)),
        ("D45:D70", fill::habitat, codes(reference::HABITATS)),
        (
            "H45:H59",
            fill::protection,
            codes(reference::PROTECTION_METHODS),
        ),
        (
            "Q21:Q26",
            fill::adult_identity,
            codes(reference::ADULT_IDENTITIES),
        ),
        ("I64:I68", fill::chick_sex, codes(reference::CHICK_SEXES)),
        (
            "H34:H36",
            fill::harvest_precision,
            codes(reference::DATE_PRECISIONS),
        ),
    ] {
        for c in cs {
            if let Some(v) = f(c) {
                assert!(in_list(range, v), "{range}: {v:?}");
            }
        }
    }
    for (i, commune) in ["NANCY", "BAR LE DUC", "EPINAL"].iter().enumerate() {
        let k = (1..=30)
            .find(|k| book.value(&fill::fiche(*k), "J4") == text(&format!("LOC-{i}")))
            .expect("exported");
        let f = fill::fiche(k);
        assert_ne!(book.value(&f, "K2"), Cell::Empty, "{f}!K2");
        assert_eq!(book.value(&f, "C5"), text(commune), "{f}!C5");
        assert_eq!(
            count_validations(&book.xml(&f)),
            count_validations(&tpl.xml(&f))
        );
    }
}

async fn seeded() -> TestApp {
    let app = TestApp::seeded().await;
    sqlx::query("UPDATE users SET role = 'data_manager' WHERE id = ?")
        .bind(COORD)
        .execute(&app.state.pool)
        .await
        .expect("grade");
    app
}
