mod common;

use axum::Router;
use axum::extract::Path;
use axum::http::{Method, StatusCode};
use axum::routing::get;
use common::*;
use serde_json::{Value, json};

fn nancy_square() -> Value {
    json!({ "type": "Feature", "properties": { "nom": "Nancy", "code": "54395" },
        "geometry": { "type": "Polygon", "coordinates": [[[6.10, 48.65], [6.25, 48.65], [6.25, 48.75], [6.10, 48.75], [6.10, 48.65]]] } })
}

fn neighbour_square() -> Value {
    json!({ "type": "Feature", "properties": { "nom": "Laxou", "code": "54329" },
        "geometry": { "type": "Polygon", "coordinates": [[[6.25, 48.65], [6.40, 48.65], [6.40, 48.75], [6.25, 48.75], [6.25, 48.65]]] } })
}

async fn fake_geo() -> String {
    async fn one(Path(code): Path<String>) -> (StatusCode, axum::Json<Value>) {
        match code.as_str() {
            "54395" => (StatusCode::OK, axum::Json(nancy_square())),
            "54329" => (StatusCode::OK, axum::Json(neighbour_square())),
            _ => (StatusCode::NOT_FOUND, axum::Json(json!({}))),
        }
    }
    async fn search() -> axum::Json<Value> {
        axum::Json(
            json!([{ "nom": "Nancy", "code": "54395", "codesPostaux": ["54000", "54100"],
            "departement": { "code": "54", "nom": "Meurthe-et-Moselle" } }]),
        )
    }
    let app = Router::new()
        .route("/communes", get(search))
        .route("/communes/{code}", get(one));
    let listener = tokio::net::TcpListener::bind("127.0.0.1:0").await.unwrap();
    let url = format!("http://{}", listener.local_addr().unwrap());
    tokio::spawn(async move { axum::serve(listener, app).await.unwrap() });
    url
}

async fn app_with(geo: &str) -> TestApp {
    let app = TestApp::with_args(&["--geo-api-url", geo]).await;
    app.seed().await;
    app
}

async fn nest_sector(app: &TestApp, id: &str) -> Option<String> {
    let (_, v) = app.get(&format!("/nests/{id}"), ADMIN).await;
    v["sector_id"].as_str().map(str::to_string)
}

#[tokio::test]
async fn a_departement_is_a_sector_and_reopens_in_the_same_mode() {
    let app = app_with("http://127.0.0.1:9").await;
    let body = json!({ "name": "Meuse", "source": { "departements": [{ "code": "55" }] } });
    let (s, v) = app.post("/sectors", ADMIN, body).await;
    assert_eq!(s, StatusCode::CREATED, "{v}");
    assert_eq!(v["properties"]["zone_label"], "Département : Meuse");
    assert_eq!(
        v["properties"]["source"]["departements"][0],
        json!({ "code": "55", "name": "Meuse" })
    );
    assert!(v["geometry"]["coordinates"].is_array());

    let (s, v) = app
        .post(
            "/sectors",
            ADMIN,
            json!({ "name": "X", "source": { "departements": [{ "code": "ZZ" }] } }),
        )
        .await;
    assert_eq!(s, StatusCode::UNPROCESSABLE_ENTITY, "{v}");

    let (_, list) = app.get("/sectors", ADMIN).await;
    assert!(
        list["features"]
            .as_array()
            .unwrap()
            .iter()
            .all(|f| f["properties"]["source"].is_object() || f["properties"]["source"].is_null())
    );
    let (_, as_coord) = app.get("/sectors", COORD).await;
    for f in as_coord["features"].as_array().unwrap() {
        assert!(f["properties"].get("source").is_none());
        assert!(f["properties"]["zone_label"].is_string());
    }
}

#[tokio::test]
async fn a_drawn_zone_assigns_nests_and_the_older_sector_wins_the_overlap() {
    let app = app_with("http://127.0.0.1:9").await;
    let around_nancy = json!([[6.17, 48.68], [6.20, 48.68], [6.20, 48.70], [6.17, 48.70]]);
    let source = json!({ "drawn": [around_nancy] });

    let (s, v) = app
        .post("/sectors/preview", ADMIN, json!({ "source": source }))
        .await;
    assert_eq!(s, StatusCode::OK, "{v}");
    let area = v["area_km2"].as_f64().unwrap();
    assert!((4.0..6.0).contains(&area), "{area}");
    assert_eq!(
        v["nest_count"], 0,
        "the seeded sector is older and keeps the nest: {v}"
    );
    let overlap = &v["overlaps"][0];
    assert_eq!(overlap["id"], SECTOR);
    assert_eq!(overlap["other_wins"], true);
    assert_eq!(overlap["nest_count"], 1);

    let far = json!({ "drawn": [[[2.0, 45.0], [2.1, 45.0], [2.1, 45.1]]] });
    let (_, v) = app
        .post("/sectors/preview", ADMIN, json!({ "source": far }))
        .await;
    assert_eq!(v["overlaps"], json!([]));

    let (s, v) = app
        .post(
            "/sectors",
            ADMIN,
            json!({ "name": "Dessin", "source": source }),
        )
        .await;
    assert_eq!(s, StatusCode::CREATED, "{v}");
    assert_eq!(v["properties"]["zone_label"], "Zone dessinée");
    assert_eq!(nest_sector(&app, NEST).await.as_deref(), Some(SECTOR));

    assert_eq!(
        app.delete(&format!("/sectors/{SECTOR}"), ADMIN).await,
        StatusCode::NO_CONTENT
    );
    let id = v["id"].as_str().unwrap();
    assert_eq!(nest_sector(&app, NEST).await.as_deref(), Some(id));
}

#[tokio::test]
async fn communes_are_the_union_of_official_contours_and_are_cached() {
    let geo = fake_geo().await;
    let app = app_with(&geo).await;
    let (s, v) = app.get("/sectors/communes?q=nancy", ADMIN).await;
    assert_eq!(s, StatusCode::OK, "{v}");
    assert_eq!(v["items"][0]["code"], "54395");
    assert_eq!(v["items"][0]["departement_name"], "Meurthe-et-Moselle");

    let source = json!({ "communes": [{ "code": "54395" }, { "code": "54329" }] });
    let (s, v) = app
        .post(
            "/sectors",
            ADMIN,
            json!({ "name": "Grand Nancy", "source": source }),
        )
        .await;
    assert_eq!(s, StatusCode::CREATED, "{v}");
    assert_eq!(v["properties"]["zone_label"], "Communes : Nancy, Laxou");
    assert_eq!(
        v["geometry"]["type"], "Polygon",
        "adjacent communes merge into one shape: {v}"
    );
    assert_eq!(app.count("SELECT COUNT(*) FROM geo_communes").await, 2);

    let offline = app.reconfigured(&["--geo-api-url", "http://127.0.0.1:9"]);
    let (s, _) = offline
        .post("/sectors/preview", ADMIN, json!({ "source": source }))
        .await;
    assert_eq!(s, StatusCode::OK, "cached contours need no network");
}

#[tokio::test]
async fn an_unreachable_boundary_service_gives_a_clear_503_and_unknown_communes_a_422() {
    let geo = fake_geo().await;
    let app = app_with(&geo).await;
    let (s, v) = app
        .post(
            "/sectors/preview",
            ADMIN,
            json!({ "source": { "communes": [{ "code": "99999" }] } }),
        )
        .await;
    assert_eq!(s, StatusCode::UNPROCESSABLE_ENTITY, "{v}");

    let down = app.reconfigured(&["--geo-api-url", "http://127.0.0.1:9"]);
    let (s, v) = down.get("/sectors/communes?q=nancy", ADMIN).await;
    assert_eq!(s, StatusCode::SERVICE_UNAVAILABLE, "{v}");
    assert_eq!(v["code"], "geo_unavailable");
    assert!(v["detail"].as_str().unwrap().contains("geo.api.gouv.fr"));
    let (s, v) = down
        .post(
            "/sectors",
            ADMIN,
            json!({ "name": "N", "source": { "communes": [{ "code": "54395" }] } }),
        )
        .await;
    assert_eq!(s, StatusCode::SERVICE_UNAVAILABLE, "{v}");
}

#[tokio::test]
async fn zones_can_combine_the_three_ways_and_a_rename_keeps_the_source() {
    let geo = fake_geo().await;
    let app = app_with(&geo).await;
    let source = json!({
        "drawn": [[[2.0, 45.0], [2.1, 45.0], [2.1, 45.1]]],
        "departements": [{ "code": "55" }],
        "communes": [{ "code": "54395" }],
    });
    let (s, v) = app
        .post(
            "/sectors",
            ADMIN,
            json!({ "name": "Mixte", "source": source }),
        )
        .await;
    assert_eq!(s, StatusCode::CREATED, "{v}");
    assert_eq!(v["geometry"]["type"], "MultiPolygon");
    let label = v["properties"]["zone_label"].as_str().unwrap();
    assert!(
        label.contains("Zone dessinée") && label.contains("Meuse") && label.contains("Nancy"),
        "{label}"
    );
    let id = v["id"].as_str().unwrap().to_string();

    let (s, v) = app
        .put(
            &format!("/sectors/{id}"),
            ADMIN,
            json!({ "name": "Mixte 2" }),
        )
        .await;
    assert_eq!(s, StatusCode::OK, "{v}");
    assert_eq!(v["properties"]["name"], "Mixte 2");
    assert_eq!(v["properties"]["source"]["departements"][0]["code"], "55");
    assert_eq!(v["properties"]["zone_label"], label);
    assert_eq!(
        app.count("SELECT COUNT(*) FROM admin_events WHERE action = 'sector_created' AND detail LIKE '%Zone dessinée%'").await,
        1
    );
}

#[tokio::test]
async fn zone_endpoints_are_admin_with_two_factor_only() {
    let app = app_with("http://127.0.0.1:9").await;
    let paths = [
        (Method::GET, "/api/v1/sectors/departements", None),
        (Method::GET, "/api/v1/sectors/communes?q=nancy", None),
        (
            Method::POST,
            "/api/v1/sectors/preview",
            Some(json!({ "source": { "departements": [{ "code": "55" }] } })),
        ),
    ];
    for (method, path, body) in paths {
        for (who, token) in [
            ("coord", app.token(COORD)),
            ("admin without 2FA", app.token_without_mfa(ADMIN)),
        ] {
            let (s, _, _) = app
                .send(method.clone(), path, Some(&token), body.clone())
                .await;
            assert_eq!(s, StatusCode::FORBIDDEN, "{who} {path}");
        }
        let (s, _, _) = app.send(method.clone(), path, None, body.clone()).await;
        assert_eq!(s, StatusCode::UNAUTHORIZED, "{path}");
    }
    let (s, v) = app.get("/sectors/departements", ADMIN).await;
    assert_eq!(s, StatusCode::OK);
    assert_eq!(v["items"].as_array().unwrap().len(), 3);
}

#[tokio::test]
async fn sector_zones_only_offer_and_accept_the_followed_territory() {
    let geo = fake_geo().await;
    let app = app_with(&geo).await;
    let (_, v) = app.get("/sectors/departements", ADMIN).await;
    let codes: Vec<&str> = v["items"]
        .as_array()
        .unwrap()
        .iter()
        .map(|d| d["code"].as_str().unwrap())
        .collect();
    assert_eq!(codes, ["54", "55", "88"]);
    for source in [
        json!({ "departements": [{ "code": "57" }] }),
        json!({ "communes": [{ "code": "57463" }] }),
    ] {
        let (s, v) = app
            .post(
                "/sectors",
                ADMIN,
                json!({ "name": "Hors", "source": source }),
            )
            .await;
        assert_eq!(s, StatusCode::UNPROCESSABLE_ENTITY, "{v}");
        assert_eq!(v["code"], "outside_territory");
        assert_eq!(
            v["detail"],
            "Hors du territoire suivi : Meurthe-et-Moselle, Meuse, Vosges"
        );
    }
    app.put(
        "/admin/territory",
        ADMIN,
        json!({ "departements": ["54", "55", "88", "57"] }),
    )
    .await;
    let (_, v) = app.get("/sectors/departements", ADMIN).await;
    assert_eq!(v["items"].as_array().unwrap().len(), 4);
    let (s, v) = app
        .post(
            "/sectors",
            ADMIN,
            json!({ "name": "Moselle", "source": { "departements": [{ "code": "57" }] } }),
        )
        .await;
    assert_eq!(s, StatusCode::CREATED, "{v}");
}
