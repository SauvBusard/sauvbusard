mod common;

use axum::http::{Method, StatusCode};
use common::media::*;
use common::*;
use sauvbusard_server::media::{poster_key, poster_thumb_key, video_key};
use serde_json::{Value, json};

async fn app() -> TestApp {
    let app = TestApp::seeded().await;
    app.insert_video(VIDEO_BOB, OBS_BOB, BOB, 1000, 100).await;
    for key in [
        video_key(VIDEO_BOB),
        poster_key(VIDEO_BOB),
        poster_thumb_key(VIDEO_BOB),
    ] {
        app.state
            .photos
            .put(&key, bytes::Bytes::from_static(b"stored"))
            .await
            .unwrap();
    }
    app
}

async fn video(app: &TestApp, user: &str) -> Reply {
    app.plain(Method::GET, &format!("/api/v1/videos/{VIDEO_BOB}"), user)
        .await
}

async fn poster(app: &TestApp, user: &str) -> StatusCode {
    app.plain(
        Method::GET,
        &format!("/api/v1/videos/{VIDEO_BOB}/poster?size=thumb"),
        user,
    )
    .await
    .status
}

async fn signed_url(app: &TestApp, user: &str) -> String {
    video(app, user).await.json()["content_url"]
        .as_str()
        .expect("content_url")
        .to_string()
}

async fn fetch_signed(app: &TestApp, url: &str) -> StatusCode {
    app.call(Method::GET, url, None, &[], Vec::new())
        .await
        .status
}

async fn listed_videos(app: &TestApp, user: &str) -> Vec<Value> {
    let (s, v) = app.get(&format!("/observations/{OBS_BOB}"), user).await;
    assert_eq!(s, StatusCode::OK, "{v}");
    v["videos"].as_array().unwrap().clone()
}

#[tokio::test]
async fn a_video_reported_three_times_is_hidden_from_others_but_not_its_author_or_admins() {
    let app = app().await;
    let before = signed_url(&app, ALICE).await;
    assert_eq!(fetch_signed(&app, &before).await, StatusCode::OK);
    assert_eq!(listed_videos(&app, ALICE).await.len(), 1);
    assert_eq!(video(&app, ALICE).await.json()["under_review"], false);

    for (n, u) in [(1, ALICE), (2, COORD), (3, ADMIN)] {
        assert_eq!(
            app.report_from(u, n, "video", VIDEO_BOB).await.0,
            StatusCode::CREATED
        );
    }
    for user in [ALICE, COORD] {
        assert_eq!(video(&app, user).await.status, StatusCode::NOT_FOUND);
        assert_eq!(poster(&app, user).await, StatusCode::NOT_FOUND);
        assert!(listed_videos(&app, user).await.is_empty());
    }
    assert_eq!(fetch_signed(&app, &before).await, StatusCode::NOT_FOUND);
    for owner in [BOB, ADMIN] {
        let seen = video(&app, owner).await;
        assert_eq!(seen.status, StatusCode::OK);
        assert_eq!(seen.json()["under_review"], true);
        assert_eq!(poster(&app, owner).await, StatusCode::OK);
        let listed = listed_videos(&app, owner).await;
        assert_eq!(listed.len(), 1);
        assert_eq!(listed[0]["under_review"], true);
        let url = signed_url(&app, owner).await;
        assert_eq!(fetch_signed(&app, &url).await, StatusCode::OK);
    }
}

#[tokio::test]
async fn a_blocked_authors_video_is_hidden_and_its_signed_url_stops_working() {
    let app = app().await;
    let url = signed_url(&app, ALICE).await;
    assert_eq!(fetch_signed(&app, &url).await, StatusCode::OK);

    let (s, _) = app
        .put(&format!("/me/blocks/{BOB}"), ALICE, json!({}))
        .await;
    assert_eq!(s, StatusCode::OK);

    assert_eq!(video(&app, ALICE).await.status, StatusCode::NOT_FOUND);
    assert_eq!(poster(&app, ALICE).await, StatusCode::NOT_FOUND);
    assert!(listed_videos(&app, ALICE).await.is_empty());
    assert_eq!(fetch_signed(&app, &url).await, StatusCode::NOT_FOUND);

    assert_eq!(video(&app, COORD).await.status, StatusCode::OK);
    assert_eq!(listed_videos(&app, COORD).await.len(), 1);
    let other = signed_url(&app, COORD).await;
    assert_eq!(fetch_signed(&app, &other).await, StatusCode::OK);
}

#[tokio::test]
async fn video_and_photo_uploads_require_the_current_rules() {
    let app = TestApp::seeded().await;
    sqlx::query("DELETE FROM terms_acceptances WHERE user_id = ?")
        .bind(ALICE)
        .execute(&app.state.pool)
        .await
        .unwrap();
    let id = vid(1);
    let refused = |r: &Reply| {
        assert_eq!(r.status, StatusCode::FORBIDDEN, "{:?}", r.json());
        assert_eq!(r.json()["detail"], "terms_required");
    };
    refused(&app.upload_photo(ALICE, &uid(9500), obs_parent()).await);
    refused(&app.create_video(ALICE, &id, obs_parent(), CLIP).await);
    assert_eq!(app.count("SELECT COUNT(*) FROM videos").await, 0);
    assert_eq!(app.count("SELECT COUNT(*) FROM photos").await, 0);

    let (s, _, _) = app
        .bearer(
            Method::POST,
            "/me/terms",
            &app.token(ALICE),
            Some(json!({"accepted_terms_version": app.state.config.terms_version})),
        )
        .await;
    assert_eq!(s, StatusCode::NO_CONTENT);
    assert_eq!(
        app.upload_photo(ALICE, &uid(9500), obs_parent())
            .await
            .status,
        StatusCode::CREATED
    );
}
