mod common;

use axum::http::{Method, StatusCode, header};
use common::media::*;
use common::obs as obs_body;
use common::*;
use serde_json::json;

fn pid(n: u32) -> String {
    uid(8000 + n)
}

#[tokio::test]
async fn upload_stores_the_device_bytes_without_metadata_and_is_idempotent() {
    let app = TestApp::seeded().await;
    let dirty = with_orientation(PHOTO, 1);
    let dirty = insert_after_soi(&dirty, &segment(0xFE, b"SECRET-COMMENT"));
    let id = pid(1);
    let (ct, body) = multipart(
        &[("id", &id), ("observation_id", OBS_PLAIN)],
        &[("file", &dirty), ("thumb", THUMB)],
    );
    let seq_before = app
        .count("SELECT seq FROM observations WHERE id = '01900000-0000-7000-8000-000000000202'")
        .await;
    let r = app
        .call(
            Method::POST,
            "/api/v1/photos",
            Some(ALICE),
            &[("content-type", ct.clone())],
            body.clone(),
        )
        .await;
    assert_eq!(r.status, StatusCode::CREATED);
    let photo = r.json();
    assert_eq!(
        (photo["width"].as_i64(), photo["height"].as_i64()),
        (Some(160), Some(120))
    );
    assert_eq!(
        photo["url_thumb"],
        format!("/api/v1/photos/{id}?size=thumb")
    );
    let seq_after = app
        .count("SELECT seq FROM observations WHERE id = '01900000-0000-7000-8000-000000000202'")
        .await;
    assert!(seq_after > seq_before);

    let again = app
        .call(
            Method::POST,
            "/api/v1/photos",
            Some(ALICE),
            &[("content-type", ct)],
            body,
        )
        .await;
    assert_eq!(again.status, StatusCode::OK);
    assert_eq!(again.json()["id"], id.as_str());

    let full = app
        .plain(Method::GET, &format!("/api/v1/photos/{id}"), BOB)
        .await;
    assert_eq!(full.status, StatusCode::OK);
    assert_eq!(full.headers[header::CONTENT_TYPE], "image/jpeg");
    assert_eq!(
        full.headers[header::CACHE_CONTROL],
        "private, max-age=31536000, immutable"
    );
    assert!(!contains(&full.body, b"SECRET"));
    assert!(!contains(&full.body, b"Exif"));
    let stored = std::fs::read(app.store_file(&format!("photos/{id}.jpg"))).unwrap();
    assert_eq!(stored, full.body);
    assert_eq!(photo["bytes"].as_i64(), Some(stored.len() as i64));
    let thumb = app
        .plain(Method::GET, &format!("/api/v1/photos/{id}?size=thumb"), BOB)
        .await;
    assert_eq!(thumb.status, StatusCode::OK);
    assert!(thumb.body.starts_with(&[0xFF, 0xD8, 0xFF, 0xE0]));

    let (_, o) = app.get(&format!("/observations/{OBS_PLAIN}"), BOB).await;
    assert_eq!(o["photos"].as_array().unwrap().len(), 1);
    let (_, pull) = app.get("/sync/pull", ALICE).await;
    let item = pull["observations"]
        .as_array()
        .unwrap()
        .iter()
        .find(|o| o["id"] == OBS_PLAIN)
        .unwrap();
    assert_eq!(item["photos"][0]["id"], id.as_str());
}

#[tokio::test]
async fn refusals_carry_the_contract_codes() {
    let app = TestApp::seeded().await;
    let send = |n: u32, file: Vec<u8>, thumb: Vec<u8>| {
        let app = &app;
        async move {
            let id = pid(n);
            let r = app
                .form(
                    "/api/v1/photos",
                    ALICE,
                    &[("id", &id), ("observation_id", OBS_PLAIN)],
                    &[("file", &file), ("thumb", &thumb)],
                )
                .await;
            (r.status, r.code())
        }
    };
    let unprocessable = StatusCode::UNPROCESSABLE_ENTITY;
    assert_eq!(
        send(10, b"\x89PNG\r\n\x1a\nxxxx".to_vec(), THUMB.to_vec()).await,
        (unprocessable, "media_unsupported_format".into())
    );
    assert_eq!(
        send(11, PHOTO.to_vec(), PHOTO[..40].to_vec()).await,
        (unprocessable, "media_unsupported_format".into())
    );
    assert_eq!(
        send(12, with_orientation(PHOTO, 6), THUMB.to_vec()).await,
        (unprocessable, "media_orientation_not_applied".into())
    );
    assert_eq!(
        send(13, gray(2049, 64), gray(400, 12)).await,
        (unprocessable, "media_dimensions_exceeded".into())
    );
    assert_eq!(
        send(14, PHOTO.to_vec(), gray(40, 40)).await,
        (unprocessable, "media_thumbnail_mismatch".into())
    );
    let mut big = vec![0xFF, 0xD8];
    big.resize(1_572_865, 0);
    assert_eq!(
        send(15, big, THUMB.to_vec()).await,
        (StatusCode::PAYLOAD_TOO_LARGE, "media_too_large".into())
    );
    let mut big_thumb = vec![0xFF, 0xD8];
    big_thumb.resize(102_401, 0);
    assert_eq!(
        send(16, PHOTO.to_vec(), big_thumb).await,
        (StatusCode::PAYLOAD_TOO_LARGE, "media_too_large".into())
    );
    assert_eq!(app.count("SELECT COUNT(*) FROM photos").await, 0);

    let missing = app
        .form(
            "/api/v1/photos",
            ALICE,
            &[("id", &pid(17)), ("observation_id", OBS_PLAIN)],
            &[("file", PHOTO)],
        )
        .await;
    assert_eq!(missing.status, unprocessable);
    assert_eq!(missing.code(), "validation");
    let both = app
        .form(
            "/api/v1/photos",
            ALICE,
            &[
                ("id", &pid(18)),
                ("observation_id", OBS_PLAIN),
                ("nest_id", NEST),
            ],
            &[("file", PHOTO), ("thumb", THUMB)],
        )
        .await;
    assert_eq!(both.status, unprocessable);
    let forbidden = app.upload_photo(BOB, &pid(19), obs_parent()).await;
    assert_eq!(forbidden.status, StatusCode::FORBIDDEN);
    let unknown = app
        .upload_photo(ALICE, &pid(20), ("observation_id", &uid(99999)))
        .await;
    assert_eq!(unknown.status, StatusCode::NOT_FOUND);
    let anonymous = app
        .call(Method::POST, "/api/v1/photos", None, &[], Vec::new())
        .await;
    assert_eq!(anonymous.status, StatusCode::UNAUTHORIZED);
}

#[tokio::test]
async fn nest_photos_follow_the_edit_rights_of_the_nest() {
    let app = TestApp::seeded().await;
    let coord = app.upload_photo(COORD, &pid(30), nest_parent()).await;
    assert_eq!(coord.status, StatusCode::CREATED);
    let other = app.upload_photo(BOB, &pid(31), nest_parent()).await;
    assert_eq!(other.status, StatusCode::FORBIDDEN);
    let (_, detail) = app.get(&format!("/nests/{NEST}"), BOB).await;
    assert_eq!(detail["photos"].as_array().unwrap().len(), 1);
    assert_eq!(detail["photos"][0]["id"], pid(30));
}

#[tokio::test]
async fn photo_count_per_entity_is_limited() {
    let app = TestApp::seeded().await;
    for n in 0..6 {
        assert_eq!(
            app.upload_photo(ALICE, &pid(30 + n), obs_parent())
                .await
                .status,
            StatusCode::CREATED
        );
    }
    let seventh = app.upload_photo(ALICE, &pid(40), obs_parent()).await;
    assert_eq!(
        (seventh.status, seventh.code().as_str()),
        (StatusCode::CONFLICT, "media_limit_reached")
    );
    let replay = app.upload_photo(ALICE, &pid(30), obs_parent()).await;
    assert_eq!(replay.status, StatusCode::OK);
    assert_eq!(
        app.delete(&format!("/photos/{}", pid(30)), ALICE).await,
        StatusCode::NO_CONTENT
    );
    assert_eq!(
        app.upload_photo(ALICE, &pid(41), obs_parent()).await.status,
        StatusCode::CREATED
    );
    for n in 0..12 {
        assert_eq!(
            app.upload_photo(ALICE, &pid(50 + n), nest_parent())
                .await
                .status,
            StatusCode::CREATED
        );
    }
    let over = app.upload_photo(ALICE, &pid(70), nest_parent()).await;
    assert_eq!(
        (over.status, over.code().as_str()),
        (StatusCode::CONFLICT, "media_limit_reached")
    );
}

#[tokio::test]
async fn global_storage_cap_refuses_new_photos_with_507() {
    let app = TestApp::with_args(&["--media-storage-max-bytes", "1000"]).await;
    app.seed().await;
    let r = app.upload_photo(ALICE, &pid(80), obs_parent()).await;
    assert_eq!(
        (r.status, r.code().as_str()),
        (StatusCode::INSUFFICIENT_STORAGE, "storage_full")
    );
    assert_eq!(app.count("SELECT COUNT(*) FROM photos").await, 0);
    let open = TestApp::with_args(&["--media-storage-max-bytes", "0"]).await;
    open.seed().await;
    assert_eq!(
        open.upload_photo(ALICE, &pid(81), obs_parent())
            .await
            .status,
        StatusCode::CREATED
    );
}

#[tokio::test]
async fn trashed_photos_are_hidden_from_other_users() {
    let app = TestApp::seeded().await;
    let id = pid(90);
    assert_eq!(
        app.upload_photo(ALICE, &id, obs_parent()).await.status,
        StatusCode::CREATED
    );
    assert_eq!(
        app.delete(&format!("/photos/{id}"), BOB).await,
        StatusCode::FORBIDDEN
    );
    assert_eq!(
        app.delete(&format!("/photos/{id}"), ALICE).await,
        StatusCode::NO_CONTENT
    );
    let path = format!("/api/v1/photos/{id}");
    assert_eq!(
        app.plain(Method::GET, &path, BOB).await.status,
        StatusCode::NOT_FOUND
    );
    assert_eq!(
        app.plain(Method::GET, &path, ALICE).await.status,
        StatusCode::OK
    );
    assert_eq!(
        app.plain(Method::GET, &path, ADMIN).await.status,
        StatusCode::OK
    );
    let anonymous = app.call(Method::GET, &path, None, &[], Vec::new()).await;
    assert_eq!(anonymous.status, StatusCode::UNAUTHORIZED);
    let (s, _) = app.post("/photos", ALICE, json!({})).await;
    assert!(s.is_client_error());
}

#[tokio::test]
async fn reference_publishes_the_media_limits() {
    let app = TestApp::with_args(&["--video-quota-bytes-per-user", "12345"]).await;
    let r = app
        .call(Method::GET, "/api/v1/reference", None, &[], Vec::new())
        .await;
    let limits = &r.json()["media_limits"];
    assert_eq!(limits["photo_max_bytes"], 1_572_864);
    assert_eq!(limits["video_chunk_bytes"], 1_048_576);
    assert_eq!(limits["video_max_duration_ms"], 30_000);
    assert_eq!(limits["video_audio"], false);
    assert_eq!(limits["poster_max_bytes"], 307_200);
    assert_eq!(limits["video_quota_bytes_per_user"], 12345);
}

#[tokio::test]
async fn seed_photos_go_through_the_media_pipeline() {
    let app = TestApp::seeded().await;
    let dir = tempfile::tempdir().unwrap();
    std::fs::create_dir_all(dir.path().join("images")).unwrap();
    std::fs::write(
        dir.path().join("images/dirty.jpg"),
        with_orientation(PHOTO_420, 1),
    )
    .unwrap();
    let doc = json!({"photos": [{
        "id": pid(95),
        "observation_id": OBS_PLAIN,
        "author_id": ALICE,
        "file": "images/dirty.jpg",
        "created_at": "2026-05-14T10:00:00.000Z",
    }]});
    let n = load_photos(&app.state, &doc, dir.path()).await.unwrap();
    assert_eq!(n, 1);
    let full = app
        .plain(Method::GET, &format!("/api/v1/photos/{}", pid(95)), BOB)
        .await;
    assert_eq!(full.status, StatusCode::OK);
    assert!(!contains(&full.body, b"SECRET"));
    let thumb = app
        .plain(
            Method::GET,
            &format!("/api/v1/photos/{}?size=thumb", pid(95)),
            BOB,
        )
        .await;
    assert_eq!(thumb.status, StatusCode::OK);
    assert!(thumb.body.starts_with(&[0xFF, 0xD8, 0xFF, 0xE0]));
    let (_, o) = app.get(&format!("/observations/{OBS_PLAIN}"), BOB).await;
    assert_eq!(o["photos"][0]["created_at"], "2026-05-14T10:00:00.000Z");
    let qa = std::path::Path::new(env!("CARGO_MANIFEST_DIR")).join("../qa/seed");
    let repo = json!({"photos": [
        {"id": pid(97), "observation_id": OBS_PLAIN, "author_id": ALICE, "file": "images/harrier_1.jpg"},
        {"id": pid(98), "nest_id": NEST, "author_id": ALICE, "file": "images/harrier_2.jpg"},
    ]});
    assert_eq!(load_photos(&app.state, &repo, &qa).await.unwrap(), 2);
    let missing = json!({"photos": [{"id": pid(96), "observation_id": OBS_PLAIN, "author_id": ALICE, "file": "nope.jpg"}]});
    assert!(load_photos(&app.state, &missing, dir.path()).await.is_err());
}

async fn load_photos(
    state: &sauvbusard_server::app::AppState,
    doc: &serde_json::Value,
    base: &std::path::Path,
) -> Result<usize, String> {
    let summary = sauvbusard_server::seed::run_in(state, doc, base).await?;
    summary
        .split_whitespace()
        .find_map(|w| w.strip_prefix("photos="))
        .and_then(|n| n.parse().ok())
        .ok_or_else(|| format!("unexpected summary {summary}"))
}

#[tokio::test]
async fn photo_uploads_stop_at_the_per_user_quota() {
    let quota = (PHOTO.len() + 10).to_string();
    let app = TestApp::with_args(&["--photo-quota-bytes-per-user", &quota]).await;
    app.seed().await;
    let upload = |n: u32, user: &'static str| {
        let (ct, body) = multipart(
            &[("id", &pid(n)), ("observation_id", OBS_PLAIN)],
            &[("file", PHOTO), ("thumb", THUMB)],
        );
        let app = &app;
        async move {
            app.call(
                Method::POST,
                "/api/v1/photos",
                Some(user),
                &[("content-type", ct)],
                body,
            )
            .await
        }
    };
    assert_eq!(upload(1, ALICE).await.status, StatusCode::CREATED);
    let over = upload(2, ALICE).await;
    assert_eq!(over.status, StatusCode::CONFLICT);
    assert_eq!(over.json()["code"], "photo_quota_exceeded");
    assert_eq!(app.count("SELECT COUNT(*) FROM photos").await, 1);
    assert_eq!(
        upload(1, ALICE).await.status,
        StatusCode::OK,
        "a replay of the stored photo is not a new upload"
    );
}

#[tokio::test(flavor = "multi_thread", worker_threads = 4)]
async fn concurrent_uploads_of_one_id_never_overwrite_another_authors_file() {
    let app = std::sync::Arc::new(TestApp::seeded().await);
    let mut rounds = Vec::new();
    for n in 0..12 {
        let (id, a_obs, b_obs) = (pid(600 + n), pid(700 + n), pid(800 + n));
        for (obs, user) in [(&a_obs, ALICE), (&b_obs, BOB)] {
            let (s, v) = app
                .post(
                    "/observations",
                    user,
                    obs_body(obs, "2026-06-01T00:00:00.000Z"),
                )
                .await;
            assert_eq!(s, StatusCode::CREATED, "{v}");
        }
        let send = |user: &'static str, obs: String, file: &'static [u8], thumb: &'static [u8]| {
            let (app, id) = (app.clone(), id.clone());
            tokio::spawn(async move {
                app.form(
                    "/api/v1/photos",
                    user,
                    &[("id", &id), ("observation_id", &obs)],
                    &[("file", file), ("thumb", thumb)],
                )
                .await
                .status
            })
        };
        rounds.push((
            id.clone(),
            send(ALICE, a_obs, PHOTO, THUMB),
            send(BOB, b_obs, PHOTO_420, THUMB_420),
        ));
    }
    for (id, alice, bob) in rounds {
        let (alice, bob) = (alice.await.unwrap(), bob.await.unwrap());
        let mut statuses = [alice, bob];
        statuses.sort();
        assert_eq!(
            statuses,
            [StatusCode::CREATED, StatusCode::FORBIDDEN],
            "{id}"
        );
        let winner = if alice == StatusCode::CREATED {
            ALICE
        } else {
            BOB
        };
        let (author, bytes): (String, i64) =
            sqlx::query_as("SELECT author_id, bytes FROM photos WHERE id = ?")
                .bind(&id)
                .fetch_one(&app.state.pool)
                .await
                .unwrap();
        assert_eq!(author, winner, "{id}");
        let full = app
            .plain(Method::GET, &format!("/api/v1/photos/{id}"), winner)
            .await;
        assert_eq!(full.status, StatusCode::OK);
        assert_eq!(full.body.len() as i64, bytes, "{id}");
    }
}
