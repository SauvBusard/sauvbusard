mod common;

use axum::http::{Method, StatusCode};
use common::*;
use serde_json::{Value, json};

async fn search(app: &TestApp, q: &str, user: &str) -> Vec<Value> {
    let (s, v) = app.get(&format!("/search?q={q}"), user).await;
    assert_eq!(s, StatusCode::OK, "{q}: {v}");
    v["items"].as_array().unwrap().clone()
}

fn kinds(hits: &[Value], kind: &str) -> usize {
    hits.iter().filter(|h| h["kind"] == kind).count()
}

async fn with_codes() -> (TestApp, String) {
    let app = TestApp::seeded().await;
    sqlx::query("UPDATE nests SET male_tag_code = 'T9X', local_code = 'LOC-77' WHERE id = ?")
        .bind(NEST)
        .execute(&app.state.pool)
        .await
        .unwrap();
    let (_, d) = app.get(&format!("/nests/{NEST}"), ALICE).await;
    let national = d["national_code"].as_str().unwrap().to_string();
    (app, national)
}

#[tokio::test]
async fn locating_fields_are_only_searched_on_nests_seen_exactly() {
    let (app, national) = with_codes().await;
    for q in [
        "lieu-dit",
        "fictif",
        "54395",
        "loc-77",
        &national,
        &national[..6],
    ] {
        for user in [ALICE, COORD, ADMIN] {
            let hits = search(&app, q, user).await;
            assert_eq!(kinds(&hits, "nest"), 1, "{user} {q}");
            assert_eq!(hits[0]["location_precision"], "exact");
        }
        let hits = search(&app, q, BOB).await;
        assert_eq!(kinds(&hits, "nest"), 0, "BOB {q}: {hits:?}");
        assert!(!Value::Array(hits).to_string().contains("Lieu-dit"));
    }
    let exact = search(&app, "lieu-dit", ALICE).await;
    assert_eq!(exact[0]["id"], NEST);
    assert!(exact[0]["label"].as_str().unwrap().contains(&national));
}

#[tokio::test]
async fn a_blurred_nest_found_by_tag_exposes_no_locating_label() {
    let (app, national) = with_codes().await;
    let hits = search(&app, "t9x", BOB).await;
    assert_eq!(kinds(&hits, "nest"), 1);
    let hit = &hits[0];
    assert_eq!(hit["id"], NEST);
    assert_eq!(hit["location_precision"], "blurred");
    assert_eq!(hit["label"], "Busard cendré · T9X");
    let text = Value::Array(hits).to_string();
    for leak in [
        "Lieu-dit",
        "54395",
        "LOC-77",
        national.as_str(),
        "48.69",
        "6.18",
    ] {
        assert!(!text.contains(leak), "{leak} in {text}");
    }
    let prefix = search(&app, "t9", BOB).await;
    assert_eq!(prefix[0]["id"], NEST);
    let by_id = search(&app, &NEST[..13], BOB).await;
    assert_eq!(kinds(&by_id, "nest"), 1);
    assert_eq!(
        by_id.iter().find(|h| h["kind"] == "nest").unwrap()["label"],
        "Nid · Busard cendré"
    );
    let owner = search(&app, "t9x", ALICE).await;
    assert_eq!(owner[0]["location_precision"], "exact");
    assert!(owner[0]["label"].as_str().unwrap().contains(&national));
}

#[tokio::test]
async fn observations_are_found_by_tag_ring_and_id() {
    let app = TestApp::seeded().await;
    let by_tag = search(&app, "A12", BOB).await;
    assert_eq!(by_tag.len(), 1);
    assert_eq!(
        (
            by_tag[0]["kind"].as_str(),
            by_tag[0]["label"].as_str(),
            by_tag[0]["sublabel"].as_str(),
            by_tag[0]["location_precision"].as_str()
        ),
        (
            Some("observation"),
            Some("Busard cendré · A12"),
            Some("14/05/2026 · 54"),
            Some("blurred")
        )
    );
    let own = search(&app, "a12", ALICE).await;
    assert_eq!(own[0]["location_precision"], "exact");
    assert_eq!(
        search(&app, "fictif-", BOB).await[0]["label"],
        "Busard cendré · FICTIF-1"
    );
    let by_id = search(&app, OBS_BOB, ALICE).await;
    assert_eq!(by_id.len(), 1);
    assert_eq!(by_id[0]["id"], OBS_BOB);
    assert_eq!(by_id[0]["label"], "Busard des roseaux · 01900000");
    assert_eq!(search(&app, "0190000", ALICE).await.len(), 0);
    assert_eq!(search(&app, "01900000", ALICE).await.len(), 7);
    assert_eq!(search(&app, "%25%25", ALICE).await.len(), 0);
    assert_eq!(
        app.delete(
            &format!("/observations/{}", "01900000-0000-7000-8000-000000000203"),
            ALICE
        )
        .await,
        StatusCode::NO_CONTENT
    );
    assert_eq!(search(&app, "A12", BOB).await.len(), 0);
}

#[tokio::test]
async fn users_and_sectors_are_listed_with_masking_and_status_rules() {
    let app = TestApp::seeded().await;
    let (pending, _) = {
        let (_, v) = app.register("pending_zoe").await;
        (v["user"]["id"].as_str().unwrap().to_string(), ())
    };
    let _ = pending;
    let hits = search(&app, "ali", BOB).await;
    assert_eq!(kinds(&hits, "user"), 1);
    assert_eq!(
        (hits[0]["label"].as_str(), hits[0]["sublabel"].as_str()),
        (Some("alice_test"), Some("Alice Fictive"))
    );
    assert_eq!(search(&app, "alice%20f", BOB).await[0]["id"], ALICE);
    assert_eq!(kinds(&search(&app, "pending_", BOB).await, "user"), 0);
    let (_, bob_account) = app.register_active("active_yan").await;
    assert_eq!(kinds(&search(&app, "active_", ALICE).await, "user"), 1);
    app.set_status(bob_account["user"]["id"].as_str().unwrap(), "suspended")
        .await;
    assert_eq!(kinds(&search(&app, "active_", ALICE).await, "user"), 0);

    assert_eq!(
        app.put(&format!("/me/blocks/{BOB}"), ALICE, json!({}))
            .await
            .0,
        StatusCode::OK
    );
    let hidden = search(&app, "bob", ALICE).await;
    assert_eq!(
        (hidden[0]["label"].as_str(), hidden[0]["sublabel"].clone()),
        (Some("Utilisateur masqué"), Value::Null)
    );
    assert_eq!(search(&app, "bob", COORD).await[0]["label"], "bob_test");
    assert!(!Value::Array(hidden).to_string().contains("bob_test"));

    let sectors = search(&app, "nancy", BOB).await;
    assert_eq!(
        (sectors[0]["kind"].as_str(), sectors[0]["label"].as_str()),
        (Some("sector"), Some("Secteur fictif Nancy"))
    );
    assert!(!Value::Array(sectors).to_string().contains("coordinates"));
}

#[tokio::test]
async fn exact_matches_rank_first_and_the_limit_applies() {
    let app = TestApp::seeded().await;
    sqlx::query("UPDATE observations SET wing_tag_code = 'A12X', tag_status = 'read' WHERE id = ?")
        .bind("01900000-0000-7000-8000-000000000211")
        .execute(&app.state.pool)
        .await
        .unwrap();
    let hits = search(&app, "a12", BOB).await;
    assert_eq!(hits.len(), 2);
    assert_eq!(hits[0]["label"], "Busard cendré · A12");
    assert_eq!(hits[1]["label"], "Busard des roseaux · A12X");
    let (s, v) = app.get("/search?q=a12&limit=1", BOB).await;
    assert_eq!(
        (s, v["items"].as_array().unwrap().len()),
        (StatusCode::OK, 1)
    );
    for bad in [
        "/search",
        "/search?q=a",
        "/search?q=a12&limit=0",
        "/search?q=a12&limit=21",
        &format!("/search?q={}", "x".repeat(65)),
    ] {
        let (s, v) = app.get(bad, BOB).await;
        assert_eq!(
            (s, v["code"].as_str()),
            (StatusCode::UNPROCESSABLE_ENTITY, Some("validation")),
            "{bad}"
        );
    }
    let t = app.token(BOB);
    let (s, _, _) = app
        .send(Method::GET, "/api/v1/search?q=a12", None, None)
        .await;
    assert_eq!(s, StatusCode::UNAUTHORIZED);
    let _ = t;
}

#[tokio::test]
async fn sixty_requests_a_minute_per_user() {
    let app = TestApp::seeded().await;
    for i in 0..60 {
        assert_eq!(
            app.get("/search?q=ali", ALICE).await.0,
            StatusCode::OK,
            "call {i}"
        );
    }
    let t = app.token(ALICE);
    let (s, h, v) = app
        .send(Method::GET, "/api/v1/search?q=ali", Some(&t), None)
        .await;
    assert_eq!(
        (s, v["code"].as_str()),
        (StatusCode::TOO_MANY_REQUESTS, Some("rate_limited"))
    );
    assert!(h.contains_key("retry-after"));
    assert_eq!(app.get("/search?q=ali", BOB).await.0, StatusCode::OK);
}
