mod common;

use axum::http::StatusCode;
use common::*;
use serde_json::{Value, json};

fn ids(v: &Value) -> Vec<String> {
    v["items"]
        .as_array()
        .expect("items")
        .iter()
        .map(|i| i["id"].as_str().expect("id").to_string())
        .collect()
}

async fn ok(app: &TestApp, path: &str, user: &str) -> Value {
    let (s, v) = app.get(path, user).await;
    assert_eq!(s, StatusCode::OK, "{path}: {v}");
    v
}

async fn ids_of(app: &TestApp, path: &str, user: &str) -> Vec<String> {
    ids(&ok(app, path, user).await)
}

async fn walk(app: &TestApp, base: &str, user: &str, page: usize) -> Vec<String> {
    let mut all = Vec::new();
    let mut cursor: Option<String> = None;
    loop {
        let sep = if base.contains('?') { '&' } else { '?' };
        let mut path = format!("{base}{sep}limit={page}");
        if let Some(c) = &cursor {
            path.push_str(&format!("&cursor={c}"));
        }
        let v = ok(app, &path, user).await;
        all.extend(ids(&v));
        match v["next_cursor"].as_str() {
            Some(c) => cursor = Some(c.to_string()),
            None => return all,
        }
        assert!(all.len() < 100, "cursor does not terminate");
    }
}

fn oid(n: u32) -> String {
    format!("01900000-0000-7000-8000-000000000{n}")
}

async fn nest_as(app: &TestApp, user: &str, n: u32, patch: Value) -> String {
    let id = uid(8000 + n);
    let mut body = nest(&id, &format!("2026-06-{:02}T10:00:00Z", n + 1));
    for (k, v) in patch.as_object().unwrap() {
        body[k] = v.clone();
    }
    let (s, v) = app.post("/nests", user, body).await;
    assert_eq!(s, StatusCode::CREATED, "{v}");
    id
}

#[tokio::test]
async fn observation_summary_has_the_contract_fields_and_the_detail_projection() {
    let app = TestApp::seeded().await;
    let v = ok(&app, "/observations?view=summary", BOB).await;
    assert_eq!(v["items"].as_array().unwrap().len(), 6);
    let keys: std::collections::BTreeSet<&str> = v["items"][0]
        .as_object()
        .unwrap()
        .keys()
        .map(String::as_str)
        .collect();
    let expected: std::collections::BTreeSet<&str> = [
        "id",
        "observed_at",
        "species",
        "sex",
        "breeding_index",
        "tag_status",
        "wing_tag_code",
        "ring_number",
        "melanistic",
        "count",
        "lat",
        "lon",
        "location_precision",
        "sensitive",
        "departement_code",
        "sector_id",
        "nest_id",
        "author_id",
        "author_pseudonym",
        "author_hidden",
        "under_review",
        "photo_count",
        "video_count",
        "votes_up",
        "votes_down",
        "score",
        "updated_at",
    ]
    .into_iter()
    .collect();
    assert_eq!(keys, expected);
    assert!(v.get("total").is_none());

    for item in v["items"].as_array().unwrap() {
        let id = item["id"].as_str().unwrap();
        let (_, detail) = app.get(&format!("/observations/{id}"), BOB).await;
        for k in [
            "lat",
            "lon",
            "location_precision",
            "sensitive",
            "species",
            "score",
        ] {
            assert_eq!(item[k], detail[k], "{id} {k}");
        }
    }
    let sensitive = v["items"]
        .as_array()
        .unwrap()
        .iter()
        .find(|i| i["id"] == OBS_SENSITIVE)
        .unwrap();
    assert_eq!(sensitive["location_precision"], "blurred");
    assert_ne!(sensitive["lat"], 48.69012);
    assert!(!v.to_string().contains("Note fictive"));
    let mine = ok(&app, "/observations?view=summary", ALICE).await;
    let exact = mine["items"]
        .as_array()
        .unwrap()
        .iter()
        .find(|i| i["id"] == OBS_SENSITIVE)
        .unwrap();
    assert_eq!(
        (exact["location_precision"].as_str(), exact["lat"].as_f64()),
        (Some("exact"), Some(48.69012))
    );
}

#[tokio::test]
async fn nest_summary_never_carries_contact_remarks_or_locating_fields_to_strangers() {
    let app = TestApp::seeded().await;
    let (s, _) = app
        .put(&format!("/nests/{NEST}"), ALICE, {
            let mut n = nest(NEST, "2026-07-01T10:00:00Z");
            n["status"] = json!("located");
            n["farmer_contact"] = json!("agriculteur-fictif@example.test");
            n["lieu_dit"] = json!("Lieu-dit fictif");
            n["commune_insee"] = json!("54395");
            n["local_code"] = json!("LOC-1");
            n["remarks"] = json!("Remarque fictive");
            n["failure_cause"] = json!("cause fictive");
            n
        })
        .await;
    assert_eq!(s, StatusCode::OK);
    for user in [ALICE, COORD, ADMIN, BOB] {
        let v = ok(&app, "/nests?view=summary", user).await;
        let item = &v["items"][0];
        for forbidden in [
            "farmer_contact",
            "remarks",
            "failure_cause",
            "photos",
            "videos",
            "visits",
        ] {
            assert!(item.get(forbidden).is_none(), "{user} sees {forbidden}");
        }
        assert!(!v.to_string().contains("agriculteur-fictif"));
        assert!(!v.to_string().contains("Remarque fictive"));
        assert_eq!(item["visit_count"], 1);
        assert!(item["last_visit_at"].is_string());
        let exact = user != BOB;
        assert_eq!(
            item["location_precision"],
            if exact { "exact" } else { "blurred" }
        );
        for k in ["lieu_dit", "commune_insee", "local_code", "national_code"] {
            assert_eq!(item[k].is_null(), !exact, "{user} {k} {item}");
        }
        assert_eq!(exact, item["lat"] == 48.69012);
        assert_eq!(item["fledged_total"], Value::Null);
    }
}

#[tokio::test]
async fn limits_are_500_in_full_view_and_5000_in_summary() {
    let app = TestApp::seeded().await;
    assert_eq!(
        app.get("/observations?limit=500", ALICE).await.0,
        StatusCode::OK
    );
    assert_eq!(
        app.get("/observations?limit=501", ALICE).await.0,
        StatusCode::UNPROCESSABLE_ENTITY
    );
    assert_eq!(
        app.get("/observations?view=summary&limit=5000", ALICE)
            .await
            .0,
        StatusCode::OK
    );
    let (s, v) = app
        .get("/observations?view=summary&limit=5001", ALICE)
        .await;
    assert_eq!(
        (s, v["code"].as_str()),
        (StatusCode::UNPROCESSABLE_ENTITY, Some("validation"))
    );
    assert_eq!(
        app.get("/nests?limit=501", ALICE).await.0,
        StatusCode::UNPROCESSABLE_ENTITY
    );
    assert_eq!(
        app.get("/nests?view=summary&limit=5000", ALICE).await.0,
        StatusCode::OK
    );
    assert_eq!(
        app.get("/nests?view=summary&limit=5001", ALICE).await.0,
        StatusCode::UNPROCESSABLE_ENTITY
    );
    assert_eq!(
        app.get("/nests?view=wide", ALICE).await.0,
        StatusCode::UNPROCESSABLE_ENTITY
    );
    assert_eq!(
        app.get("/observations?limit=0", ALICE).await.0,
        StatusCode::UNPROCESSABLE_ENTITY
    );
}

#[tokio::test]
async fn include_total_counts_every_match_regardless_of_the_page() {
    let app = TestApp::seeded().await;
    let page = ok(&app, "/observations?limit=2&include_total=true", BOB).await;
    assert_eq!((page["total"].as_i64(), ids(&page).len()), (Some(6), 2));
    let next = page["next_cursor"].as_str().unwrap();
    let second = ok(
        &app,
        &format!("/observations?limit=2&include_total=true&cursor={next}"),
        BOB,
    )
    .await;
    assert_eq!(second["total"], 6);
    let filtered = ok(
        &app,
        "/observations?species=cyaneus&include_total=true&view=summary",
        BOB,
    )
    .await;
    assert_eq!(
        (filtered["total"].as_i64(), ids(&filtered).len()),
        (Some(2), 2)
    );
    let nests = ok(&app, "/nests?include_total=true&limit=1", BOB).await;
    assert_eq!(nests["total"], 1);
    let none = ok(&app, "/observations?year=1999&include_total=true", BOB).await;
    assert_eq!((none["total"].as_i64(), ids(&none).len()), (Some(0), 0));
    assert!(ok(&app, "/observations", BOB).await.get("total").is_none());
    assert_eq!(
        app.delete(&format!("/observations/{OBS_PLAIN}"), ALICE)
            .await,
        StatusCode::NO_CONTENT
    );
    assert_eq!(
        ok(&app, "/observations?include_total=true", BOB).await["total"],
        5
    );
}

#[tokio::test]
async fn every_observation_sort_pages_consistently_and_ties_break_on_id() {
    let app = TestApp::seeded().await;
    for sort in [
        "observed_at",
        "-observed_at",
        "updated_at",
        "-updated_at",
        "species",
        "-species",
        "breeding_index",
        "-breeding_index",
        "count",
        "-count",
        "score",
        "-score",
        "author",
        "-author",
        "departement",
        "-departement",
    ] {
        let whole = ids_of(&app, &format!("/observations?sort={sort}&limit=500"), BOB).await;
        assert_eq!(whole.len(), 6, "{sort}");
        for page in [1, 2, 4] {
            assert_eq!(
                walk(&app, &format!("/observations?sort={sort}"), BOB, page).await,
                whole,
                "{sort} by {page}"
            );
        }
        let summary = ids_of(
            &app,
            &format!("/observations?view=summary&sort={sort}"),
            BOB,
        )
        .await;
        assert_eq!(summary, whole, "{sort} summary");
    }
    let asc = ids_of(&app, "/observations?sort=breeding_index", BOB).await;
    let desc = ids_of(&app, "/observations?sort=-breeding_index", BOB).await;
    assert_eq!(asc[5], OBS_SENSITIVE);
    assert_eq!(desc[0], OBS_SENSITIVE);
    let by_species = ids_of(&app, "/observations?sort=species", BOB).await;
    assert_eq!(by_species.last().unwrap(), &oid(203));
    assert_eq!(by_species[0], oid(211));
    let (s, v) = app.get("/observations?sort=notes", BOB).await;
    assert_eq!(
        (s, v["code"].as_str()),
        (StatusCode::UNPROCESSABLE_ENTITY, Some("validation"))
    );
    assert_eq!(
        app.get("/observations?sort=lat", BOB).await.0,
        StatusCode::UNPROCESSABLE_ENTITY
    );
    let (s, _) = app
        .get("/observations?sort=score&cursor=bm90LWEtbnVtYmVyfHg", BOB)
        .await;
    assert_eq!(s, StatusCode::UNPROCESSABLE_ENTITY);
}

#[tokio::test]
async fn score_sort_follows_the_counted_votes() {
    let app = TestApp::seeded().await;
    for (u, base) in [(COORD, 8400), (ADMIN, 8410)] {
        for k in 0..3 {
            let (s, v) = app
                .post(
                    "/observations",
                    u,
                    obs(&uid(base + k), "2026-06-01T10:00:00Z"),
                )
                .await;
            assert_eq!(s, StatusCode::CREATED, "{v}");
        }
    }
    for (voter, target, value) in [
        (BOB, OBS_PLAIN, 1),
        (COORD, OBS_PLAIN, 1),
        (ADMIN, OBS_PLAIN, 1),
        (BOB, &oid(203), 1),
        (COORD, &oid(203), -1),
    ] {
        let (s, v) = app
            .put(
                &format!("/observations/{target}/vote"),
                voter,
                json!({"value": value}),
            )
            .await;
        assert_eq!(s, StatusCode::OK, "{v}");
    }
    let (_, a) = app.get(&format!("/observations/{OBS_PLAIN}"), BOB).await;
    let (_, b) = app.get(&format!("/observations/{}", oid(203)), BOB).await;
    let (sa, sb) = (a["score"].as_f64().unwrap(), b["score"].as_f64().unwrap());
    assert!(sa > sb, "{sa} {sb}");
    assert!(sa > 0.0);
    let desc = ids_of(&app, "/observations?sort=-score&limit=500", BOB).await;
    assert_eq!(desc[0], OBS_PLAIN);
    let asc = ids_of(&app, "/observations?sort=score&limit=500", BOB).await;
    assert_eq!(asc.last().unwrap(), OBS_PLAIN);
    let summary = ok(
        &app,
        "/observations?sort=-score&view=summary&limit=1&include_total=true",
        BOB,
    )
    .await;
    assert_eq!(summary["items"][0]["score"].as_f64().unwrap(), sa);
    assert_eq!(summary["total"], 12);
    assert_eq!(walk(&app, "/observations?sort=-score", BOB, 2).await, desc);
    assert_eq!(walk(&app, "/observations?sort=score", BOB, 5).await, asc);
}

#[tokio::test]
async fn observation_filters_each_select_the_expected_rows() {
    let app = TestApp::seeded().await;
    let all = |p: String| {
        let app = &app;
        async move {
            let mut v = ids_of(app, &p, BOB).await;
            v.sort();
            v
        }
    };
    let alice_ids = vec![OBS_SENSITIVE.to_string(), OBS_PLAIN.to_string(), oid(203)];
    let mut alice_sorted = alice_ids.clone();
    alice_sorted.sort();
    assert_eq!(all("/observations?species=pygargus".into()).await, {
        let mut v = vec![OBS_SENSITIVE.to_string(), oid(203)];
        v.sort();
        v
    });
    assert_eq!(
        all("/observations?species=pygargus,aeruginosus".into())
            .await
            .len(),
        4
    );
    assert_eq!(all("/observations?breeding_min=4".into()).await.len(), 2);
    assert_eq!(
        all("/observations?breeding_min=0&breeding_max=1".into())
            .await
            .len(),
        3
    );
    assert_eq!(all("/observations?breeding_max=2".into()).await.len(), 4);
    assert_eq!(all("/observations?year=2026".into()).await.len(), 6);
    assert_eq!(all("/observations?year=2025".into()).await.len(), 0);
    assert_eq!(
        all(format!("/observations?author_id={ALICE}")).await,
        alice_sorted
    );
    assert_eq!(all(format!("/observations?author_id={BOB}")).await.len(), 3);
    assert_eq!(ids_of(&app, "/observations?mine=true", BOB).await.len(), 3);
    assert_eq!(
        ids_of(&app, "/observations?mine=true", ALICE).await.len(),
        3
    );
    assert_eq!(
        all(format!("/observations?author_id={ALICE}&mine=true"))
            .await
            .len(),
        0
    );
    assert_eq!(
        all(format!("/observations?sector_id={SECTOR}")).await.len(),
        3
    );
    assert_eq!(
        all("/observations?departement=54".into()).await,
        alice_sorted
    );
    assert_eq!(all("/observations?departement=88".into()).await.len(), 3);
    assert_eq!(all("/observations?region=44".into()).await.len(), 6);
    assert_eq!(all("/observations?region=11".into()).await.len(), 0);
    assert_eq!(all("/observations?sex=male".into()).await.len(), 2);
    assert_eq!(all("/observations?sex=male,pair".into()).await.len(), 3);
    assert_eq!(
        all("/observations?tag_status=read".into()).await,
        vec![oid(203)]
    );
    assert_eq!(
        all("/observations?tag_status=no,read".into()).await.len(),
        2
    );
    assert_eq!(all("/observations?tag=a1".into()).await, vec![oid(203)]);
    assert_eq!(all("/observations?tag=fictif".into()).await, vec![oid(203)]);
    assert_eq!(all("/observations?tag=zz".into()).await.len(), 0);
    assert_eq!(all("/observations?tag=%25".into()).await.len(), 0);
    assert_eq!(
        all("/observations?from=2026-05-15&to=2026-05-16".into())
            .await
            .len(),
        3
    );
    assert_eq!(all("/observations?to=2026-05-14".into()).await.len(), 3);
    assert_eq!(
        all("/observations?species=pygargus&sex=female&breeding_min=4".into()).await,
        vec![oid(203)]
    );
    for bad in [
        "species=dodo",
        "sex=robot",
        "tag_status=x",
        "breeding_max=x",
        "author_id=nope",
        "sector_id=1",
        "has_media=maybe",
    ] {
        assert_eq!(
            app.get(&format!("/observations?{bad}"), BOB).await.0,
            StatusCode::UNPROCESSABLE_ENTITY,
            "{bad}"
        );
    }
}

#[tokio::test]
async fn nest_link_and_media_filters_on_observations() {
    let app = TestApp::seeded().await;
    let mut linked = obs(&uid(8101), "2026-06-01T10:00:00Z");
    linked["nest_id"] = json!(NEST);
    assert_eq!(
        app.post("/observations", ALICE, linked).await.0,
        StatusCode::CREATED
    );
    assert_eq!(
        ids_of(&app, &format!("/observations?nest_id={NEST}"), BOB).await,
        vec![uid(8101)]
    );
    app.insert_photo(&uid(8201), Some(OBS_PLAIN), None, ALICE)
        .await;
    app.insert_video(&uid(8301), OBS_BOB, BOB, 100, 10).await;
    assert_eq!(
        ids_of(&app, "/observations?has_media=true&sort=observed_at", ALICE).await,
        vec![OBS_PLAIN.to_string(), OBS_BOB.to_string()]
    );
    assert_eq!(
        ids_of(&app, "/observations?has_media=false", ALICE)
            .await
            .len(),
        5
    );
    sqlx::query("UPDATE photos SET deleted_at = '2026-06-01T00:00:00.000Z'")
        .execute(&app.state.pool)
        .await
        .unwrap();
    assert_eq!(
        ids_of(&app, "/observations?has_media=true", ALICE).await,
        vec![OBS_BOB.to_string()]
    );
}

#[tokio::test]
async fn has_media_ignores_media_the_caller_cannot_see() {
    let app = TestApp::seeded().await;
    app.insert_video(&uid(8301), OBS_BOB, BOB, 100, 10).await;
    for (n, u) in [(1, ALICE), (2, COORD), (3, ADMIN)] {
        assert_eq!(
            app.report_from(u, n, "video", &uid(8301)).await.0,
            StatusCode::CREATED
        );
    }
    assert!(
        ids_of(&app, "/observations?has_media=true", ALICE)
            .await
            .is_empty()
    );
    assert_eq!(
        ids_of(&app, "/observations?has_media=true", BOB).await,
        vec![OBS_BOB.to_string()]
    );
    assert_eq!(
        ids_of(&app, "/observations?has_media=true", ADMIN).await,
        vec![OBS_BOB.to_string()]
    );
    assert_eq!(
        ids_of(&app, "/observations?has_media=false", ALICE)
            .await
            .len(),
        6
    );
    let blocked = TestApp::seeded().await;
    blocked
        .insert_video(&uid(8302), OBS_BOB, BOB, 100, 10)
        .await;
    assert_eq!(
        ids_of(&blocked, "/observations?has_media=true", ALICE)
            .await
            .len(),
        1
    );
    assert_eq!(
        blocked
            .put(&format!("/me/blocks/{BOB}"), ALICE, json!({}))
            .await
            .0,
        StatusCode::OK
    );
    assert!(
        ids_of(&blocked, "/observations?has_media=true", ALICE)
            .await
            .is_empty()
    );
}

#[tokio::test]
async fn author_sort_does_not_order_hidden_authors() {
    let app = TestApp::seeded().await;
    assert_eq!(
        app.put(&format!("/me/blocks/{BOB}"), ALICE, json!({}))
            .await
            .0,
        StatusCode::OK
    );
    let hidden = |v: &[String]| {
        v.iter()
            .filter(|i| ["211", "212", "213"].iter().any(|n| i.ends_with(n)))
            .cloned()
            .collect::<Vec<_>>()
    };
    let asc = ids_of(&app, "/observations?sort=author&limit=500", ALICE).await;
    let mut by_id = hidden(&asc);
    assert_eq!(asc[..3], by_id[..]);
    by_id.sort();
    assert_eq!(hidden(&asc), by_id);
    let desc = ids_of(&app, "/observations?sort=-author&limit=500", ALICE).await;
    let mut tail = hidden(&desc);
    assert_eq!(desc[3..], tail[..]);
    tail.sort_by(|a, b| b.cmp(a));
    assert_eq!(hidden(&desc), tail);
}

#[tokio::test]
async fn nest_filters_each_select_the_expected_rows() {
    let app = TestApp::seeded().await;
    let a = nest_as(&app, ALICE, 1, json!({"status": "protected", "habitat": "BLE", "protection_method": "CGT", "farmer_agreement": "yes", "male_tag_code": "T9X", "commune_insee": "54395", "lieu_dit": "Ferme secrète", "season_year": 2025})).await;
    let b = nest_as(&app, BOB, 2, json!({"status": "fledged", "species": "cyaneus", "habitat": "COL", "protection_method": "NON", "farmer_agreement": "no", "female_ring": "RING-77", "lat": 48.17, "lon": 6.45})).await;
    let ids = |p: &str, u: &str| {
        let p = p.to_string();
        let u = u.to_string();
        let app = &app;
        async move {
            let mut v = ids_of(app, &format!("/nests{p}"), &u).await;
            v.sort();
            v
        }
    };
    let sorted = |mut v: Vec<String>| {
        v.sort();
        v
    };
    assert_eq!(ids("?status=protected", BOB).await, vec![a.clone()]);
    assert_eq!(
        ids("?status=protected,fledged", BOB).await,
        sorted(vec![a.clone(), b.clone()])
    );
    assert_eq!(ids("?species=cyaneus", BOB).await, vec![b.clone()]);
    assert_eq!(ids("?year=2025", BOB).await, vec![a.clone()]);
    assert_eq!(
        ids("?year=2026", BOB).await,
        sorted(vec![NEST.to_string(), b.clone()])
    );
    assert_eq!(ids("?habitat=BLE", BOB).await, vec![a.clone()]);
    assert_eq!(
        ids("?habitat=BLE,COL", BOB).await,
        sorted(vec![a.clone(), b.clone()])
    );
    assert_eq!(ids("?protection_method=CGT", BOB).await, vec![a.clone()]);
    assert_eq!(ids("?farmer_agreement=no", BOB).await, vec![b.clone()]);
    assert_eq!(
        ids("?farmer_agreement=yes,no", BOB).await,
        sorted(vec![a.clone(), b.clone()])
    );
    assert_eq!(ids("?tag=t9", BOB).await, vec![a.clone()]);
    assert_eq!(ids("?tag=ring-7", BOB).await, vec![b.clone()]);
    assert_eq!(ids("?departement=88", BOB).await, vec![b.clone()]);
    assert_eq!(
        ids("?departement=54", BOB).await,
        sorted(vec![NEST.to_string(), a.clone()])
    );
    assert_eq!(ids("?region=44", BOB).await.len(), 3);
    assert_eq!(
        ids(&format!("?author_id={BOB}"), ALICE).await,
        vec![b.clone()]
    );
    assert_eq!(ids("?mine=true", BOB).await, vec![b.clone()]);
    assert_eq!(
        ids(&format!("?sector_id={SECTOR}"), BOB).await,
        sorted(vec![NEST.to_string(), a.clone()])
    );
    assert_eq!(
        ids("?bbox=6.0,48.6,6.3,48.8", BOB).await,
        sorted(vec![NEST.to_string(), a.clone()])
    );
    for bad in [
        "status=nope",
        "habitat=XXX",
        "protection_method=ZZ",
        "farmer_agreement=maybe",
        "q=a",
        "tag=",
        "author_id=7",
    ] {
        assert_eq!(
            app.get(&format!("/nests?{bad}"), BOB).await.0,
            StatusCode::UNPROCESSABLE_ENTITY,
            "{bad}"
        );
    }
}

#[tokio::test]
async fn text_search_on_nests_only_matches_nests_seen_exactly() {
    let app = TestApp::seeded().await;
    let a = nest_as(
        &app,
        ALICE,
        1,
        json!({"commune_insee": "55001", "lieu_dit": "Ferme secrète", "local_code": "LOC-42"}),
    )
    .await;
    let (_, detail) = app.get(&format!("/nests/{a}"), ALICE).await;
    let national = detail["national_code"].as_str().unwrap().to_string();
    assert!(!national.is_empty());
    for q in [
        "secrète",
        "ferme",
        "loc-42",
        "55001",
        &national,
        &national[2..9],
    ] {
        for (user, expected) in [(ALICE, 1), (COORD, 1), (ADMIN, 1), (BOB, 0)] {
            let v = ok(
                &app,
                &format!("/nests?q={q}&view=summary&include_total=true"),
                user,
            )
            .await;
            assert_eq!(v["total"], expected, "{user} {q}");
            assert_eq!(ids(&v).len(), expected as usize, "{user} {q}");
        }
    }
    let outsider = ok(&app, "/nests?q=Lieu-dit&include_total=true", BOB).await;
    assert_eq!(outsider["total"], 0);
    let author = ok(&app, "/nests?q=Lieu-dit", ALICE).await;
    assert_eq!(ids(&author), vec![NEST.to_string()]);
    assert_eq!(
        ok(&app, "/nests?q=100%25", ALICE).await["items"]
            .as_array()
            .unwrap()
            .len(),
        0
    );
}

#[tokio::test]
async fn nest_sorts_page_consistently_and_hide_the_order_of_locating_codes() {
    let app = TestApp::seeded().await;
    let mut created = vec![NEST.to_string()];
    for n in 1..=3u32 {
        let species = if n == 2 { "cyaneus" } else { "pygargus" };
        let id = nest_as(&app, ALICE, n, json!({"commune_insee": format!("5439{n}"), "species": species, "fledged_before_harvest": 4 - n as i64, "nest_found_on": format!("2026-05-{:02}", 10 + n), "fledging_on": format!("2026-07-{:02}", 10 - n)})).await;
        created.push(id);
    }
    for sort in [
        "updated_at",
        "-updated_at",
        "national_code",
        "-national_code",
        "species",
        "-species",
        "status",
        "-status",
        "nest_found_on",
        "-nest_found_on",
        "fledging_on",
        "-fledging_on",
        "fledged_total",
        "-fledged_total",
        "departement",
        "-departement",
    ] {
        for user in [ALICE, BOB] {
            let whole = ids_of(&app, &format!("/nests?sort={sort}&limit=500"), user).await;
            assert_eq!(whole.len(), 4, "{sort}");
            assert_eq!(
                walk(&app, &format!("/nests?sort={sort}"), user, 1).await,
                whole,
                "{sort} {user}"
            );
            assert_eq!(
                walk(&app, &format!("/nests?view=summary&sort={sort}"), user, 3).await,
                whole,
                "{sort} {user} summary"
            );
        }
    }
    let by_code = ids_of(&app, "/nests?sort=national_code", ALICE).await;
    let mut coded = Vec::new();
    for id in &created {
        let (_, d) = app.get(&format!("/nests/{id}"), ALICE).await;
        coded.push((d["national_code"].as_str().unwrap().to_string(), id.clone()));
    }
    coded.sort();
    assert_eq!(
        by_code,
        coded.iter().map(|(_, id)| id.clone()).collect::<Vec<_>>()
    );

    let mut by_id = created.clone();
    by_id.sort();
    assert_eq!(ids_of(&app, "/nests?sort=national_code", BOB).await, by_id);
    by_id.reverse();
    assert_eq!(ids_of(&app, "/nests?sort=-national_code", BOB).await, by_id);
    let fledged = ids_of(&app, "/nests?sort=-fledged_total", ALICE).await;
    assert_eq!(
        fledged[..3],
        [created[1].clone(), created[2].clone(), created[3].clone()]
    );
    assert_eq!(fledged[3], NEST);
    assert_eq!(
        app.get("/nests?sort=remarks", BOB).await.0,
        StatusCode::UNPROCESSABLE_ENTITY
    );
}

#[tokio::test]
async fn trashed_rows_are_left_out_of_lists_and_totals() {
    let app = TestApp::seeded().await;
    assert_eq!(
        app.delete(&format!("/nests/{NEST}"), ALICE).await,
        StatusCode::NO_CONTENT
    );
    let v = ok(&app, "/nests?view=summary&include_total=true", ALICE).await;
    assert_eq!((v["total"].as_i64(), ids(&v).len()), (Some(0), 0));
}
