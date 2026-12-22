mod common;

use axum::http::StatusCode;
use common::*;
use serde_json::{Value, json};

async fn ok(app: &TestApp, path: &str, user: &str) -> Value {
    let (s, v) = app.get(path, user).await;
    assert_eq!(s, StatusCode::OK, "{path}: {v}");
    v
}

fn ids(v: &Value) -> Vec<String> {
    v["items"]
        .as_array()
        .unwrap()
        .iter()
        .map(|i| {
            i["photo"]["id"]
                .as_str()
                .or_else(|| i["video"]["id"].as_str())
                .unwrap()
                .to_string()
        })
        .collect()
}

async fn stocked() -> TestApp {
    let app = TestApp::seeded().await;
    app.insert_photo(PHOTO_ALICE, Some(OBS_PLAIN), None, ALICE)
        .await;
    app.insert_photo(PHOTO_BOB, Some(OBS_BOB), None, BOB).await;
    app.insert_video(VIDEO_BOB, OBS_BOB, BOB, 1000, 10).await;
    app.insert_photo(&uid(9101), None, Some(NEST), ALICE).await;
    sqlx::query("UPDATE photos SET created_at = '2026-05-15T10:00:00.000Z' WHERE id = ?")
        .bind(PHOTO_BOB)
        .execute(&app.state.pool)
        .await
        .unwrap();
    sqlx::query("UPDATE videos SET created_at = '2026-05-16T10:00:00.000Z' WHERE id = ?")
        .bind(VIDEO_BOB)
        .execute(&app.state.pool)
        .await
        .unwrap();
    app
}

#[tokio::test]
async fn media_is_listed_newest_first_with_parent_context() {
    let app = stocked().await;
    let v = ok(&app, "/media", ALICE).await;
    assert_eq!(
        ids(&v),
        vec![
            VIDEO_BOB.to_string(),
            PHOTO_BOB.to_string(),
            uid(9101),
            PHOTO_ALICE.to_string()
        ]
    );
    let items = v["items"].as_array().unwrap();
    assert_eq!(items.len(), 4);
    assert_eq!(
        (items[0]["kind"].as_str(), items[1]["kind"].as_str()),
        (Some("video"), Some("photo"))
    );
    assert_eq!(items[0]["video"]["id"], VIDEO_BOB);
    assert_eq!(items[0]["photo"], Value::Null);
    assert_eq!(items[1]["video"], Value::Null);
    assert_eq!(items[0]["parent_type"], "observation");
    assert_eq!(items[0]["parent_id"], OBS_BOB);
    assert_eq!(items[0]["species"], "aeruginosus");
    assert_eq!(items[0]["date"], "2026-05-16");
    assert_eq!(items[0]["author_pseudonym"], "bob_test");
    assert_eq!(items[0]["author_hidden"], false);
    assert_eq!(items[0]["video"]["under_review"], false);
    let nest_item = items
        .iter()
        .find(|i| i["photo"]["id"] == uid(9101))
        .unwrap();
    assert_eq!(
        (
            nest_item["parent_type"].as_str(),
            nest_item["parent_id"].as_str(),
            nest_item["species"].as_str()
        ),
        (Some("nest"), Some(NEST), Some("pygargus"))
    );
    assert!(
        nest_item["parent_label"]
            .as_str()
            .unwrap()
            .starts_with("Nid")
    );
    assert!(
        items[0]["video"]["content_url"]
            .as_str()
            .unwrap()
            .contains("/videos/")
    );
}

#[tokio::test]
async fn filters_and_cursor_pagination() {
    let app = stocked().await;
    let kinds = |v: &Value| {
        v["items"]
            .as_array()
            .unwrap()
            .iter()
            .map(|i| i["kind"].as_str().unwrap().to_string())
            .collect::<Vec<_>>()
    };
    assert_eq!(
        kinds(&ok(&app, "/media?type=video", ALICE).await),
        ["video"]
    );
    assert_eq!(kinds(&ok(&app, "/media?type=photo", ALICE).await).len(), 3);
    assert_eq!(
        app.get("/media?type=audio", ALICE).await.0,
        StatusCode::UNPROCESSABLE_ENTITY
    );
    assert_eq!(ids(&ok(&app, "/media?mine=true", ALICE).await).len(), 2);
    assert_eq!(
        ids(&ok(&app, &format!("/media?author_id={BOB}"), ALICE).await).len(),
        2
    );
    assert_eq!(
        ids(&ok(&app, "/media?species=pygargus", ALICE).await).len(),
        1
    );
    assert_eq!(
        ids(&ok(&app, "/media?species=cyaneus", ALICE).await),
        vec![PHOTO_ALICE.to_string()]
    );
    assert_eq!(
        ids(&ok(&app, "/media?species=aeruginosus", ALICE).await).len(),
        2
    );
    assert_eq!(
        ids(&ok(&app, "/media?from=2026-05-16", ALICE).await),
        vec![VIDEO_BOB.to_string(), PHOTO_BOB.to_string()]
    );
    let early = ids(&ok(&app, "/media?to=2026-05-15", ALICE).await);
    assert!(early.contains(&PHOTO_ALICE.to_string()));
    assert!(!early.contains(&VIDEO_BOB.to_string()) && !early.contains(&PHOTO_BOB.to_string()));
    assert_eq!(
        ids(&ok(&app, &format!("/media?sector_id={SECTOR}"), ALICE).await).len(),
        2
    );
    assert_eq!(
        ids(&ok(&app, "/media?departement=88", ALICE).await).len(),
        2
    );
    assert_eq!(
        app.get("/media?limit=501", ALICE).await.0,
        StatusCode::UNPROCESSABLE_ENTITY
    );
    assert_eq!(
        app.get("/media?limit=0", ALICE).await.0,
        StatusCode::UNPROCESSABLE_ENTITY
    );

    let whole = ids(&ok(&app, "/media", ALICE).await);
    let mut walked = Vec::new();
    let mut cursor = String::new();
    loop {
        let v = ok(&app, &format!("/media?limit=1{cursor}"), ALICE).await;
        walked.extend(ids(&v));
        match v["next_cursor"].as_str() {
            Some(c) => cursor = format!("&cursor={c}"),
            None => break,
        }
    }
    assert_eq!(walked, whole);
    assert_eq!(
        app.get("/media?cursor=%25%25", ALICE).await.0,
        StatusCode::UNPROCESSABLE_ENTITY
    );
}

#[tokio::test]
async fn hidden_trashed_and_unfinished_media_never_appear() {
    let app = stocked().await;
    for (n, u) in [(1, ALICE), (2, COORD), (3, ADMIN)] {
        assert_eq!(
            app.report_from(u, n, "photo", PHOTO_BOB).await.0,
            StatusCode::CREATED
        );
    }
    let for_alice = ids(&ok(&app, "/media", ALICE).await);
    assert!(!for_alice.contains(&PHOTO_BOB.to_string()));
    let for_author = ok(&app, "/media", BOB).await;
    let reviewed = for_author["items"]
        .as_array()
        .unwrap()
        .iter()
        .find(|i| i["photo"]["id"] == PHOTO_BOB)
        .unwrap();
    assert_eq!(reviewed["photo"]["under_review"], true);
    assert!(ids(&ok(&app, "/media", ADMIN).await).contains(&PHOTO_BOB.to_string()));

    assert_eq!(
        app.put(&format!("/me/blocks/{BOB}"), ALICE, json!({}))
            .await
            .0,
        StatusCode::OK
    );
    assert_eq!(
        ids(&ok(&app, "/media", ALICE).await),
        vec![uid(9101), PHOTO_ALICE.to_string()]
    );
    assert_eq!(ids(&ok(&app, "/media", ALICE).await).len(), 2);

    let app = stocked().await;
    sqlx::query("UPDATE videos SET status = 'uploading' WHERE id = ?")
        .bind(VIDEO_BOB)
        .execute(&app.state.pool)
        .await
        .unwrap();
    assert!(!ids(&ok(&app, "/media", ALICE).await).contains(&VIDEO_BOB.to_string()));
    assert!(ids(&ok(&app, "/media", BOB).await).contains(&VIDEO_BOB.to_string()));

    let app = stocked().await;
    assert_eq!(
        app.delete(&format!("/observations/{OBS_BOB}"), BOB).await,
        StatusCode::NO_CONTENT
    );
    assert_eq!(ids(&ok(&app, "/media", ALICE).await).len(), 2);
    assert_eq!(
        app.delete(&format!("/nests/{NEST}"), ALICE).await,
        StatusCode::NO_CONTENT
    );
    assert_eq!(
        ids(&ok(&app, "/media", ALICE).await),
        vec![PHOTO_ALICE.to_string()]
    );
    sqlx::query("UPDATE photos SET deleted_at = '2026-06-01T00:00:00.000Z' WHERE id = ?")
        .bind(PHOTO_ALICE)
        .execute(&app.state.pool)
        .await
        .unwrap();
    assert!(ids(&ok(&app, "/media", ALICE).await).is_empty());
    assert_eq!(
        app.send(axum::http::Method::GET, "/api/v1/media", None, None)
            .await
            .0,
        StatusCode::UNAUTHORIZED
    );
}

#[tokio::test]
async fn a_page_stays_full_when_hidden_items_are_skipped() {
    let app = stocked().await;
    for (n, u) in [(1, ALICE), (2, COORD), (3, ADMIN)] {
        assert_eq!(
            app.report_from(u, n, "video", VIDEO_BOB).await.0,
            StatusCode::CREATED
        );
    }
    let v = ok(&app, "/media?limit=2", ALICE).await;
    assert_eq!(ids(&v).len(), 2);
    assert!(!ids(&v).contains(&VIDEO_BOB.to_string()));
    assert!(v["next_cursor"].is_string());
    let rest = ok(
        &app,
        &format!(
            "/media?limit=2&cursor={}",
            v["next_cursor"].as_str().unwrap()
        ),
        ALICE,
    )
    .await;
    assert_eq!(ids(&rest).len(), 1);
    assert!(rest["next_cursor"].is_null());
}
