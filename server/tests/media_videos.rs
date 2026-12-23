mod common;

use axum::http::{Method, StatusCode, header};
use chrono::Duration;
use common::media::*;
use common::*;
use sauvbusard_server::media::upload::purge_abandoned;

use sauvbusard_server::photos::{PhotoStore, StoreFuture, StoredObject};
use std::sync::Arc;
use std::sync::atomic::{AtomicUsize, Ordering};

struct FlakyStore {
    inner: Arc<dyn PhotoStore>,
    video_failures: AtomicUsize,
    video_puts: AtomicUsize,
}

impl PhotoStore for FlakyStore {
    fn put<'a>(&'a self, key: &'a str, data: bytes::Bytes) -> StoreFuture<'a, ()> {
        if key.starts_with("videos/") && key.ends_with(".mp4") {
            if self
                .video_failures
                .try_update(Ordering::SeqCst, Ordering::SeqCst, |n| n.checked_sub(1))
                .is_ok()
            {
                return Box::pin(async { Err("injected store failure".to_string()) });
            }
            self.video_puts.fetch_add(1, Ordering::SeqCst);
        }
        self.inner.put(key, data)
    }
    fn get<'a>(&'a self, key: &'a str) -> StoreFuture<'a, Option<bytes::Bytes>> {
        self.inner.get(key)
    }
    fn delete<'a>(&'a self, key: &'a str) -> StoreFuture<'a, ()> {
        self.inner.delete(key)
    }
    fn size<'a>(&'a self, key: &'a str) -> StoreFuture<'a, Option<u64>> {
        self.inner.size(key)
    }
    fn get_range<'a>(
        &'a self,
        key: &'a str,
        start: u64,
        end: u64,
    ) -> StoreFuture<'a, bytes::Bytes> {
        self.inner.get_range(key, start, end)
    }
    fn list<'a>(&'a self, prefix: &'a str) -> StoreFuture<'a, Vec<StoredObject>> {
        self.inner.list(prefix)
    }
}

async fn flaky_app(failures: usize) -> (TestApp, Arc<FlakyStore>) {
    let slot = Arc::new(std::sync::Mutex::new(None));
    let captured = slot.clone();
    let app = TestApp::seeded_with_store(move |inner| {
        let store = Arc::new(FlakyStore {
            inner,
            video_failures: AtomicUsize::new(failures),
            video_puts: AtomicUsize::new(0),
        });
        *captured.lock().unwrap() = Some(store.clone());
        store
    })
    .await;
    let store = slot.lock().unwrap().take().expect("store");
    (app, store)
}

fn clip() -> Vec<u8> {
    Mp4 {
        udta: true,
        uuid: true,
        edts: true,
        chunks: 3,
        ..Mp4::new()
    }
    .build()
}

fn stored(app: &TestApp, id: &str) -> Vec<u8> {
    std::fs::read(app.store_file(&format!("videos/{id}.mp4"))).expect("stored video")
}

async fn complete(app: &TestApp, id: &str, parent: (&str, &str), video: &[u8]) -> Reply {
    let created = app.create_video(ALICE, id, parent, video).await;
    assert_eq!(
        created.status,
        StatusCode::CREATED,
        "{}",
        String::from_utf8_lossy(&created.body)
    );
    app.upload_all(ALICE, id, video, 700).await
}

fn path_of(url: &str) -> String {
    url.to_string()
}

#[tokio::test]
async fn chunked_upload_completes_rewrites_and_publishes_the_video() {
    let app = TestApp::seeded().await;
    let id = vid(1);
    let video = clip();
    let seq_before = app
        .count("SELECT seq FROM observations WHERE id = '01900000-0000-7000-8000-000000000202'")
        .await;
    let created = app.create_video(ALICE, &id, obs_parent(), &video).await;
    assert_eq!(created.status, StatusCode::CREATED);
    let v = created.json();
    assert_eq!(
        (v["status"].as_str(), v["received_bytes"].as_i64()),
        (Some("uploading"), Some(0))
    );
    assert!(v["content_url"].is_null() && v["width"].is_null() && v["codec"].is_null());
    assert_eq!(v["poster_width"], 160);
    assert_eq!(
        app.count("SELECT seq FROM observations WHERE id = '01900000-0000-7000-8000-000000000202'")
            .await,
        seq_before
    );

    let mid = app.put_chunk(ALICE, &id, &video, 0, 700).await;
    assert_eq!(mid.status, StatusCode::OK);
    assert_eq!(mid.json()["status"], "uploading");
    assert_eq!(mid.json()["received_bytes"], 700);
    assert!(app.part_file(&id).exists());

    let done = {
        let mut at = 700;
        let mut last = None;
        while at < video.len() {
            let end = (at + 700).min(video.len());
            last = Some(app.put_chunk(ALICE, &id, &video, at, end).await);
            at = end;
        }
        last.unwrap()
    };
    assert_eq!(done.status, StatusCode::OK);
    let v = done.json();
    assert_eq!(v["status"], "ready");
    assert_eq!(
        (
            v["width"].as_i64(),
            v["height"].as_i64(),
            v["rotation"].as_i64()
        ),
        (Some(640), Some(360), Some(0))
    );
    assert_eq!(v["duration_ms"], 2000);
    assert_eq!(v["codec"], "avc1.4d001f");
    assert!(v["ready_at"].is_string() && v["content_url_expires_at"].is_string());
    let bytes = stored(&app, &id);
    assert_eq!(v["bytes"].as_i64(), Some(bytes.len() as i64));
    assert!(bytes.len() < video.len());
    assert_eq!(v["received_bytes"], v["bytes"]);
    for secret in [&b"SECRET-UDTA"[..], b"SECRET-UUID", b"elst"] {
        assert!(contains(&video, secret) || secret == b"elst");
        assert!(!contains(&bytes, secret));
    }
    assert!(!app.part_file(&id).exists());
    assert!(
        app.count("SELECT seq FROM observations WHERE id = '01900000-0000-7000-8000-000000000202'")
            .await
            > seq_before
    );

    let (_, o) = app.get(&format!("/observations/{OBS_PLAIN}"), BOB).await;
    assert_eq!(o["videos"].as_array().unwrap().len(), 1);
    assert_eq!(o["videos"][0]["id"], id.as_str());

    let seen = app
        .plain(Method::GET, &format!("/api/v1/videos/{id}"), BOB)
        .await;
    assert_eq!(seen.status, StatusCode::OK);
    let url = path_of(seen.json()["content_url"].as_str().unwrap());
    assert!(url.starts_with(&format!("/api/v1/videos/{id}/content?exp=")));
    let anonymous = app.call(Method::GET, &url, None, &[], Vec::new()).await;
    assert_eq!(anonymous.status, StatusCode::OK);
    assert_eq!(anonymous.body, bytes);
    assert_eq!(anonymous.headers[header::CONTENT_TYPE], "video/mp4");
    assert_eq!(anonymous.headers[header::ACCEPT_RANGES], "bytes");
    assert_eq!(
        anonymous.headers[header::CACHE_CONTROL],
        "private, max-age=3600"
    );
    assert_eq!(anonymous.headers[header::REFERRER_POLICY], "no-referrer");

    let part = app
        .call(
            Method::GET,
            &url,
            None,
            &[("range", "bytes=10-19".into())],
            Vec::new(),
        )
        .await;
    assert_eq!(part.status, StatusCode::PARTIAL_CONTENT);
    assert_eq!(part.body, bytes[10..20]);
    assert_eq!(
        part.headers[header::CONTENT_RANGE],
        format!("bytes 10-19/{}", bytes.len())
    );
    let tail = app
        .call(
            Method::GET,
            &url,
            None,
            &[("range", "bytes=-5".into())],
            Vec::new(),
        )
        .await;
    assert_eq!(tail.body, bytes[bytes.len() - 5..]);
    let open = app
        .call(
            Method::GET,
            &url,
            None,
            &[("range", format!("bytes={}-", bytes.len() - 3))],
            Vec::new(),
        )
        .await;
    assert_eq!(open.status, StatusCode::PARTIAL_CONTENT);
    assert_eq!(open.body.len(), 3);
    let beyond = app
        .call(
            Method::GET,
            &url,
            None,
            &[("range", format!("bytes={}-", bytes.len()))],
            Vec::new(),
        )
        .await;
    assert_eq!(beyond.status, StatusCode::RANGE_NOT_SATISFIABLE);
    assert_eq!(
        beyond.headers[header::CONTENT_RANGE],
        format!("bytes */{}", bytes.len())
    );

    let bearer = app
        .plain(Method::GET, &format!("/api/v1/videos/{id}/content"), BOB)
        .await;
    assert_eq!(bearer.status, StatusCode::OK);
    let none = app
        .call(
            Method::GET,
            &format!("/api/v1/videos/{id}/content"),
            None,
            &[],
            Vec::new(),
        )
        .await;
    assert_eq!(none.status, StatusCode::UNAUTHORIZED);

    for (size, w) in [("thumb", 40), ("full", 160)] {
        let p = app
            .plain(
                Method::GET,
                &format!("/api/v1/videos/{id}/poster?size={size}"),
                BOB,
            )
            .await;
        assert_eq!(p.status, StatusCode::OK);
        assert_eq!(
            p.headers[header::CACHE_CONTROL],
            "private, max-age=31536000, immutable"
        );
        assert_eq!(image::load_from_memory(&p.body).unwrap().width(), w);
    }
    let replay = app.put_chunk(ALICE, &id, &video, 0, 700).await;
    assert_eq!(replay.status, StatusCode::OK);
    assert_eq!(replay.json()["status"], "ready");
    let again = app.create_video(ALICE, &id, obs_parent(), &video).await;
    assert_eq!(
        (
            again.status,
            again.json()["status"].as_str().map(str::to_string)
        ),
        (StatusCode::OK, Some("ready".into()))
    );
}

#[tokio::test]
async fn real_encoder_file_uploads_end_to_end() {
    let app = TestApp::seeded().await;
    let id = vid(2);
    let done = complete(&app, &id, obs_parent(), CLIP).await;
    assert_eq!(done.json()["status"], "ready");
    assert_eq!(
        done.json()["codec"].as_str().map(|c| &c[..7]),
        Some("avc1.4d")
    );
    assert!(!contains(&stored(&app, &id), b"SECRET-TITLE"));
}

#[tokio::test]
async fn interrupted_upload_resumes_from_the_server_offset() {
    let app = TestApp::seeded().await;
    let id = vid(3);
    let video = clip();
    assert_eq!(
        app.create_video(ALICE, &id, obs_parent(), &video)
            .await
            .status,
        StatusCode::CREATED
    );
    assert_eq!(
        app.put_chunk(ALICE, &id, &video, 0, 600).await.status,
        StatusCode::OK
    );
    assert_eq!(
        app.put_chunk(ALICE, &id, &video, 600, 1200).await.status,
        StatusCode::OK
    );

    let resumed = app.create_video(ALICE, &id, obs_parent(), &video).await;
    assert_eq!(resumed.status, StatusCode::OK);
    assert_eq!(resumed.json()["received_bytes"], 1200);

    let retried = app.put_chunk(ALICE, &id, &video, 600, 1200).await;
    assert_eq!(retried.status, StatusCode::OK);
    assert_eq!(retried.json()["received_bytes"], 1200);
    assert_eq!(std::fs::metadata(app.part_file(&id)).unwrap().len(), 1200);

    let skipped = app.put_chunk(ALICE, &id, &video, 1800, 2400).await;
    assert_eq!(skipped.status, StatusCode::CONFLICT);
    assert_eq!(skipped.code(), "upload_offset_mismatch");
    assert_eq!(skipped.headers["upload-offset"], "1200");

    let mut at = 1200;
    let mut last = None;
    while at < video.len() {
        let end = (at + 900).min(video.len());
        last = Some(app.put_chunk(ALICE, &id, &video, at, end).await);
        at = end;
    }
    assert_eq!(last.unwrap().json()["status"], "ready");
}

#[tokio::test]
async fn out_of_order_and_malformed_chunks_are_refused() {
    let app = TestApp::seeded().await;
    let id = vid(4);
    let video = clip();
    app.create_video(ALICE, &id, obs_parent(), &video).await;
    let ahead = app.put_chunk(ALICE, &id, &video, 100, 200).await;
    assert_eq!(
        (ahead.status, ahead.code().as_str()),
        (StatusCode::CONFLICT, "upload_offset_mismatch")
    );
    assert_eq!(ahead.headers["upload-offset"], "0");
    assert!(!app.part_file(&id).exists());

    let path = format!("/api/v1/videos/{id}/content");
    let wrong_total = app
        .call(
            Method::PUT,
            &path,
            Some(ALICE),
            &[("content-range", "bytes 0-99/5".into())],
            vec![0; 100],
        )
        .await;
    assert_eq!(
        (wrong_total.status, wrong_total.code().as_str()),
        (StatusCode::CONFLICT, "upload_offset_mismatch")
    );
    let total = video.len();
    for (range, len) in [
        ("garbage".to_string(), 10),
        (format!("bytes 0-9/{total}"), 5),
        (format!("bytes 9-0/{total}"), 10),
        (format!("bytes 0-{total}/{total}"), total + 1),
    ] {
        let r = app
            .call(
                Method::PUT,
                &path,
                Some(ALICE),
                &[("content-range", range.clone())],
                vec![0; len],
            )
            .await;
        assert_eq!(r.status, StatusCode::UNPROCESSABLE_ENTITY, "{range}");
    }
    let missing = app
        .call(Method::PUT, &path, Some(ALICE), &[], vec![0; 10])
        .await;
    assert_eq!(missing.status, StatusCode::UNPROCESSABLE_ENTITY);
    assert_eq!(app.count("SELECT received_bytes FROM videos").await, 0);

    let big = vec![0u8; 1_048_577];
    let range = format!("bytes 0-{}/{}", big.len() - 1, big.len());
    let r = app
        .call(
            Method::PUT,
            &path,
            Some(ALICE),
            &[("content-range", range)],
            big,
        )
        .await;
    assert_eq!(
        (r.status, r.code().as_str()),
        (StatusCode::PAYLOAD_TOO_LARGE, "media_too_large")
    );
    let huge = vec![0u8; 1_100_000];
    let range = format!("bytes 0-{}/{}", huge.len() - 1, huge.len());
    let r = app
        .call(
            Method::PUT,
            &path,
            Some(ALICE),
            &[("content-range", range)],
            huge,
        )
        .await;
    assert_eq!(r.status, StatusCode::PAYLOAD_TOO_LARGE);

    let stranger = app.put_chunk(BOB, &id, &video, 0, 100).await;
    assert_eq!(stranger.status, StatusCode::NOT_FOUND);
    let unknown = app.put_chunk(ALICE, &vid(99), &video, 0, 100).await;
    assert_eq!(unknown.status, StatusCode::NOT_FOUND);
}

#[tokio::test]
async fn checksum_mismatch_erases_the_upload() {
    let app = TestApp::seeded().await;
    let id = vid(5);
    let video = clip();
    let wrong = sha256_hex(b"something else");
    app.create_video_declared(ALICE, &id, obs_parent(), video.len() as u64, &wrong)
        .await;
    let r = app.upload_all(ALICE, &id, &video, 800).await;
    assert_eq!(
        (r.status, r.code().as_str()),
        (StatusCode::UNPROCESSABLE_ENTITY, "upload_checksum_mismatch")
    );
    assert_eq!(app.count("SELECT COUNT(*) FROM videos").await, 0);
    assert!(!app.part_file(&id).exists());
    assert!(!app.store_file(&format!("videos/{id}_poster.jpg")).exists());
    assert!(!app.store_file(&format!("videos/{id}.mp4")).exists());
    assert_eq!(
        app.plain(Method::GET, &format!("/api/v1/videos/{id}"), ALICE)
            .await
            .status,
        StatusCode::NOT_FOUND
    );
}

#[tokio::test]
async fn invalid_video_is_refused_with_its_code_and_erased() {
    let app = TestApp::seeded().await;
    let cases = [
        (
            Mp4 {
                audio: true,
                ..Mp4::new()
            },
            "video_extra_tracks",
        ),
        (
            Mp4 {
                sample_entry: *b"hvc1",
                ..Mp4::new()
            },
            "video_codec_unsupported",
        ),
        (
            Mp4 {
                duration_ms: 31_000,
                ..Mp4::new()
            },
            "video_too_long",
        ),
        (
            Mp4 {
                duration_ms: 500,
                ..Mp4::new()
            },
            "video_too_short",
        ),
        (
            Mp4 {
                fps: 60,
                ..Mp4::new()
            },
            "video_frame_rate_exceeded",
        ),
        (
            Mp4 {
                duration_ms: 1000,
                fps: 10,
                sample_size: 60_000,
                ..Mp4::new()
            },
            "video_bitrate_exceeded",
        ),
        (
            Mp4 {
                width: 2560,
                height: 1440,
                ..Mp4::new()
            },
            "media_dimensions_exceeded",
        ),
        (
            Mp4 {
                fragmented: true,
                ..Mp4::new()
            },
            "media_unsupported_format",
        ),
    ];
    for (n, (spec, code)) in cases.into_iter().enumerate() {
        let id = vid(10 + n as u32);
        let video = spec.build();
        assert_eq!(
            app.create_video(ALICE, &id, obs_parent(), &video)
                .await
                .status,
            StatusCode::CREATED,
            "{code}"
        );
        let r = app.upload_all(ALICE, &id, &video, 1_048_576).await;
        assert_eq!(
            (r.status, r.code()),
            (StatusCode::UNPROCESSABLE_ENTITY, code.to_string())
        );
        assert_eq!(app.count("SELECT COUNT(*) FROM videos").await, 0, "{code}");
        assert!(!app.part_file(&id).exists());
    }
}

#[tokio::test]
async fn size_limit_and_field_validation_on_creation() {
    let app = TestApp::seeded().await;
    let sha = sha256_hex(b"x");
    let r = app
        .create_video_declared(ALICE, &vid(20), obs_parent(), 16_777_217, &sha)
        .await;
    assert_eq!(
        (r.status, r.code().as_str()),
        (StatusCode::PAYLOAD_TOO_LARGE, "media_too_large")
    );
    for (bytes, sha) in [
        ("0", sha.as_str()),
        ("abc", sha.as_str()),
        ("100", "ABC"),
        ("100", ""),
    ] {
        let r = app
            .form(
                "/api/v1/videos",
                ALICE,
                &[
                    ("id", &vid(21)),
                    obs_parent(),
                    ("bytes", bytes),
                    ("sha256", sha),
                ],
                &[("poster", PHOTO), ("poster_thumb", THUMB)],
            )
            .await;
        assert_eq!(r.status, StatusCode::UNPROCESSABLE_ENTITY, "{bytes} {sha}");
    }
    let r = app
        .form(
            "/api/v1/videos",
            ALICE,
            &[
                ("id", &vid(22)),
                obs_parent(),
                ("bytes", "100"),
                ("sha256", &sha),
            ],
            &[("poster", PHOTO)],
        )
        .await;
    assert_eq!(r.status, StatusCode::UNPROCESSABLE_ENTITY);
    for (poster, thumb, code) in [
        (
            with_orientation(PHOTO, 6),
            THUMB.to_vec(),
            "media_orientation_not_applied",
        ),
        (gray(1281, 64), gray(400, 12), "media_dimensions_exceeded"),
        (PHOTO.to_vec(), gray(40, 40), "media_thumbnail_mismatch"),
        (
            b"not a jpeg".to_vec(),
            THUMB.to_vec(),
            "media_unsupported_format",
        ),
    ] {
        let r = app
            .form(
                "/api/v1/videos",
                ALICE,
                &[
                    ("id", &vid(23)),
                    obs_parent(),
                    ("bytes", "100"),
                    ("sha256", &sha),
                ],
                &[("poster", &poster), ("poster_thumb", &thumb)],
            )
            .await;
        assert_eq!(
            (r.status, r.code()),
            (StatusCode::UNPROCESSABLE_ENTITY, code.to_string())
        );
    }
    let mut big = vec![0xFF, 0xD8];
    big.resize(307_201, 0);
    let r = app
        .form(
            "/api/v1/videos",
            ALICE,
            &[
                ("id", &vid(24)),
                obs_parent(),
                ("bytes", "100"),
                ("sha256", &sha),
            ],
            &[("poster", &big), ("poster_thumb", THUMB)],
        )
        .await;
    assert_eq!(
        (r.status, r.code().as_str()),
        (StatusCode::PAYLOAD_TOO_LARGE, "media_too_large")
    );
    assert_eq!(app.count("SELECT COUNT(*) FROM videos").await, 0);
    let stranger = app
        .create_video_declared(BOB, &vid(25), obs_parent(), 100, &sha)
        .await;
    assert_eq!(stranger.status, StatusCode::FORBIDDEN);
}

#[tokio::test]
async fn video_count_per_entity_includes_uploads_in_progress() {
    let app = TestApp::seeded().await;
    let video = clip();
    assert_eq!(
        app.create_video(ALICE, &vid(30), obs_parent(), &video)
            .await
            .status,
        StatusCode::CREATED
    );
    let second = app
        .create_video(ALICE, &vid(31), obs_parent(), &video)
        .await;
    assert_eq!(
        (second.status, second.code().as_str()),
        (StatusCode::CONFLICT, "media_limit_reached")
    );
    assert_eq!(
        app.create_video(ALICE, &vid(32), nest_parent(), &video)
            .await
            .status,
        StatusCode::CREATED
    );
    assert_eq!(
        app.create_video(ALICE, &vid(33), nest_parent(), &video)
            .await
            .status,
        StatusCode::CREATED
    );
    let third = app
        .create_video(ALICE, &vid(34), nest_parent(), &video)
        .await;
    assert_eq!(
        (third.status, third.code().as_str()),
        (StatusCode::CONFLICT, "media_limit_reached")
    );
    assert_eq!(
        app.delete(&format!("/videos/{}", vid(30)), ALICE).await,
        StatusCode::NO_CONTENT
    );
    assert_eq!(
        app.create_video(ALICE, &vid(35), obs_parent(), &video)
            .await
            .status,
        StatusCode::CREATED
    );
}

#[tokio::test]
async fn per_user_quota_counts_declared_sizes_and_is_released_by_deletion() {
    let app = TestApp::with_args(&["--video-quota-bytes-per-user", "100000"]).await;
    app.seed().await;
    let sha = sha256_hex(b"x");
    let first = app
        .create_video_declared(ALICE, &vid(40), obs_parent(), 90_000, &sha)
        .await;
    assert_eq!(first.status, StatusCode::CREATED);
    let second = app
        .create_video_declared(ALICE, &vid(41), nest_parent(), 90_000, &sha)
        .await;
    assert_eq!(
        (second.status, second.code().as_str()),
        (StatusCode::CONFLICT, "video_quota_exceeded")
    );
    let other = app
        .create_video_declared(BOB, &vid(42), ("observation_id", OBS_BOB), 90_000, &sha)
        .await;
    assert_eq!(other.status, StatusCode::CREATED);
    assert_eq!(
        app.delete(&format!("/videos/{}", vid(40)), ALICE).await,
        StatusCode::NO_CONTENT
    );
    let retry = app
        .create_video_declared(ALICE, &vid(41), nest_parent(), 90_000, &sha)
        .await;
    assert_eq!(retry.status, StatusCode::CREATED);
    let (_, me) = app.get("/me", ALICE).await;
    assert!(me["video_bytes_used"].as_i64().unwrap() > 90_000);
}

#[tokio::test]
async fn global_storage_cap_refuses_new_videos_with_507() {
    let app = TestApp::with_args(&["--media-storage-max-bytes", "5000"]).await;
    app.seed().await;
    let sha = sha256_hex(b"x");
    let r = app
        .create_video_declared(ALICE, &vid(50), obs_parent(), 4000, &sha)
        .await;
    assert_eq!(
        (r.status, r.code().as_str()),
        (StatusCode::INSUFFICIENT_STORAGE, "storage_full")
    );
    assert_eq!(app.count("SELECT COUNT(*) FROM videos").await, 0);
    let ok = app
        .create_video_declared(ALICE, &vid(51), obs_parent(), 500, &sha)
        .await;
    assert_eq!(ok.status, StatusCode::CREATED);
}

#[tokio::test]
async fn abandoned_uploads_are_purged_after_the_ttl() {
    let app = TestApp::seeded().await;
    let video = clip();
    let (old, fresh) = (vid(60), vid(61));
    app.create_video(ALICE, &old, obs_parent(), &video).await;
    app.put_chunk(ALICE, &old, &video, 0, 500).await;
    app.state.clock.advance(Duration::hours(20));
    app.create_video(ALICE, &fresh, nest_parent(), &video).await;
    app.put_chunk(ALICE, &fresh, &video, 0, 500).await;
    std::fs::write(
        app.dir
            .path()
            .join("uploads")
            .join(format!("{}.part", vid(62))),
        b"orphan",
    )
    .unwrap();

    assert_eq!(
        purge_abandoned(&app.state, app.state.clock.now())
            .await
            .unwrap(),
        0
    );
    assert_eq!(app.count("SELECT COUNT(*) FROM videos").await, 2);

    app.state.clock.advance(Duration::hours(5));
    assert_eq!(
        purge_abandoned(&app.state, app.state.clock.now())
            .await
            .unwrap(),
        1
    );
    assert_eq!(app.count("SELECT COUNT(*) FROM videos").await, 1);
    assert!(!app.part_file(&old).exists());
    assert!(!app.store_file(&format!("videos/{old}_poster.jpg")).exists());
    assert!(
        !app.store_file(&format!("videos/{old}_poster_thumb.jpg"))
            .exists()
    );
    assert!(app.part_file(&fresh).exists());
    assert!(!app.part_file(&vid(62)).exists());

    app.state.clock.advance(Duration::hours(25));
    assert_eq!(
        purge_abandoned(&app.state, app.state.clock.now())
            .await
            .unwrap(),
        1
    );
    assert_eq!(app.count("SELECT COUNT(*) FROM videos").await, 0);
    assert_eq!(
        app.put_chunk(ALICE, &fresh, &video, 500, 1000).await.status,
        StatusCode::NOT_FOUND
    );
}

#[tokio::test]
async fn ready_videos_survive_the_abandoned_upload_purge() {
    let app = TestApp::seeded().await;
    let id = vid(63);
    complete(&app, &id, obs_parent(), CLIP).await;
    app.state.clock.advance(Duration::hours(100));
    assert_eq!(
        purge_abandoned(&app.state, app.state.clock.now())
            .await
            .unwrap(),
        0
    );
    assert_eq!(
        app.count("SELECT COUNT(*) FROM videos WHERE status = 'ready'")
            .await,
        1
    );
    assert!(app.store_file(&format!("videos/{id}.mp4")).exists());
}

#[tokio::test]
async fn signed_urls_expire_and_cannot_be_forged() {
    let app = TestApp::seeded().await;
    let id = vid(70);
    complete(&app, &id, obs_parent(), CLIP).await;
    let fetch = |url: String, headers: Vec<(&'static str, String)>| {
        let app = &app;
        async move {
            app.call(Method::GET, &url, None, &headers, Vec::new())
                .await
        }
    };
    let url = app
        .plain(Method::GET, &format!("/api/v1/videos/{id}"), BOB)
        .await
        .json()["content_url"]
        .as_str()
        .unwrap()
        .to_string();
    assert_eq!(fetch(url.clone(), vec![]).await.status, StatusCode::OK);

    let sig_at = url.find("sig=").unwrap();
    let mut forged = url.clone();
    forged.replace_range(
        sig_at + 4..sig_at + 5,
        if &url[sig_at + 4..sig_at + 5] == "A" {
            "B"
        } else {
            "A"
        },
    );
    assert_eq!(fetch(forged, vec![]).await.status, StatusCode::UNAUTHORIZED);
    let swapped = url.replace(&format!("u={BOB}"), &format!("u={ADMIN}"));
    assert_eq!(
        fetch(swapped, vec![]).await.status,
        StatusCode::UNAUTHORIZED
    );
    let other_video = url.replace(&id, &vid(71));
    assert_eq!(
        fetch(other_video, vec![]).await.status,
        StatusCode::UNAUTHORIZED
    );
    let later = url.replace("exp=", "exp=9");
    assert_eq!(fetch(later, vec![]).await.status, StatusCode::UNAUTHORIZED);
    let unsigned = format!("/api/v1/videos/{id}/content?exp=1&u={BOB}");
    assert_eq!(
        fetch(unsigned, vec![]).await.status,
        StatusCode::UNAUTHORIZED
    );

    app.set_status(BOB, "suspended").await;
    assert_eq!(
        fetch(url.clone(), vec![]).await.status,
        StatusCode::UNAUTHORIZED
    );
    app.set_status(BOB, "active").await;
    assert_eq!(fetch(url.clone(), vec![]).await.status, StatusCode::OK);

    app.state.clock.advance(Duration::seconds(3599));
    assert_eq!(fetch(url.clone(), vec![]).await.status, StatusCode::OK);
    app.state.clock.advance(Duration::seconds(2));
    assert_eq!(fetch(url, vec![]).await.status, StatusCode::UNAUTHORIZED);
    let fresh = app
        .plain(Method::GET, &format!("/api/v1/videos/{id}"), BOB)
        .await
        .json()["content_url"]
        .as_str()
        .unwrap()
        .to_string();
    assert_eq!(fetch(fresh, vec![]).await.status, StatusCode::OK);
}

#[tokio::test]
async fn visibility_follows_status_trash_and_account_state() {
    let app = TestApp::seeded().await;
    let id = vid(80);
    let video = clip();
    app.create_video(ALICE, &id, obs_parent(), &video).await;
    app.put_chunk(ALICE, &id, &video, 0, 500).await;
    let path = format!("/api/v1/videos/{id}");
    let poster = format!("{path}/poster");

    assert_eq!(
        app.plain(Method::GET, &path, ALICE).await.status,
        StatusCode::OK
    );
    assert_eq!(
        app.plain(Method::GET, &poster, ALICE).await.status,
        StatusCode::OK
    );
    assert_eq!(
        app.plain(Method::GET, &path, BOB).await.status,
        StatusCode::NOT_FOUND
    );
    assert_eq!(
        app.plain(Method::GET, &poster, BOB).await.status,
        StatusCode::NOT_FOUND
    );
    assert_eq!(
        app.plain(Method::GET, &path, ADMIN).await.status,
        StatusCode::NOT_FOUND
    );
    let (_, o) = app.get(&format!("/observations/{OBS_PLAIN}"), ALICE).await;
    assert_eq!(o["videos"][0]["status"], "uploading");
    let (_, o) = app.get(&format!("/observations/{OBS_PLAIN}"), BOB).await;
    assert!(o["videos"].as_array().unwrap().is_empty());
    assert_eq!(
        app.plain(Method::GET, &format!("{path}/content"), ALICE)
            .await
            .status,
        StatusCode::NOT_FOUND
    );

    app.upload_from(ALICE, &id, &video, 500, 700).await;
    assert_eq!(
        app.plain(Method::GET, &path, BOB).await.status,
        StatusCode::OK
    );
    assert_eq!(
        app.plain(Method::GET, &format!("{path}?x=1"), COORD)
            .await
            .status,
        StatusCode::OK
    );
    assert_eq!(
        app.plain(Method::GET, &format!("{poster}?size=huge"), BOB)
            .await
            .status,
        StatusCode::UNPROCESSABLE_ENTITY
    );
    let anon = app.call(Method::GET, &path, None, &[], Vec::new()).await;
    assert_eq!(anon.status, StatusCode::UNAUTHORIZED);

    let (_, pending) = app.register("pending_viewer").await;
    let token = pending["access_token"].as_str().unwrap().to_string();
    let r = app.send(Method::GET, &path, Some(&token), None).await;
    assert_eq!(r.0, StatusCode::FORBIDDEN);

    assert_eq!(
        app.delete(&format!("/videos/{id}"), BOB).await,
        StatusCode::FORBIDDEN
    );
    assert_eq!(
        app.delete(&format!("/videos/{id}"), ALICE).await,
        StatusCode::NO_CONTENT
    );
    assert_eq!(
        app.delete(&format!("/videos/{id}"), ALICE).await,
        StatusCode::NO_CONTENT
    );
    for (user, expected) in [
        (BOB, StatusCode::NOT_FOUND),
        (ALICE, StatusCode::OK),
        (ADMIN, StatusCode::OK),
    ] {
        assert_eq!(app.plain(Method::GET, &path, user).await.status, expected);
        assert_eq!(app.plain(Method::GET, &poster, user).await.status, expected);
    }
    assert_eq!(
        app.plain(Method::GET, &format!("{path}/content"), BOB)
            .await
            .status,
        StatusCode::NOT_FOUND
    );
    assert_eq!(
        app.plain(Method::GET, &format!("{path}/content"), ALICE)
            .await
            .status,
        StatusCode::OK
    );
    let (_, o) = app.get(&format!("/observations/{OBS_PLAIN}"), ALICE).await;
    assert!(o["videos"].as_array().unwrap().is_empty());
    assert!(app.store_file(&format!("videos/{id}.mp4")).exists());
}

#[tokio::test]
async fn deleting_an_unfinished_upload_erases_everything_at_once() {
    let app = TestApp::seeded().await;
    let id = vid(81);
    let video = clip();
    app.create_video(ALICE, &id, obs_parent(), &video).await;
    app.put_chunk(ALICE, &id, &video, 0, 500).await;
    assert!(app.part_file(&id).exists());
    assert_eq!(
        app.delete(&format!("/videos/{id}"), BOB).await,
        StatusCode::FORBIDDEN
    );
    assert_eq!(
        app.delete(&format!("/videos/{id}"), ALICE).await,
        StatusCode::NO_CONTENT
    );
    assert_eq!(app.count("SELECT COUNT(*) FROM videos").await, 0);
    assert!(!app.part_file(&id).exists());
    assert!(!app.store_file(&format!("videos/{id}_poster.jpg")).exists());
    assert_eq!(
        app.delete(&format!("/videos/{id}"), ALICE).await,
        StatusCode::NOT_FOUND
    );
}

#[tokio::test]
async fn permanent_deletion_removes_the_video_files() {
    let app = TestApp::seeded().await;
    let id = vid(82);
    complete(&app, &id, obs_parent(), CLIP).await;
    assert_eq!(
        app.delete(&format!("/videos/{id}"), ALICE).await,
        StatusCode::NO_CONTENT
    );
    assert_eq!(
        app.delete(&format!("/trash/video/{id}"), ALICE).await,
        StatusCode::NO_CONTENT
    );
    assert_eq!(app.count("SELECT COUNT(*) FROM videos").await, 0);
    for key in [
        format!("videos/{id}.mp4"),
        format!("videos/{id}_poster.jpg"),
        format!("videos/{id}_poster_thumb.jpg"),
    ] {
        assert!(!app.store_file(&key).exists(), "{key}");
    }
}

#[tokio::test]
async fn concurrent_completions_are_serialised() {
    let app = TestApp::seeded().await;
    let videos: Vec<(String, Vec<u8>)> = (0..3)
        .map(|n| {
            (
                vid(90 + n),
                Mp4 {
                    sample_size: 400 + n * 10,
                    ..Mp4::new()
                }
                .build(),
            )
        })
        .collect();
    let parents = [obs_parent(), nest_parent(), ("observation_id", OBS_BOB)];
    let users = [ALICE, ALICE, BOB];
    for (i, (id, v)) in videos.iter().enumerate() {
        assert_eq!(
            app.create_video(users[i], id, parents[i], v).await.status,
            StatusCode::CREATED
        );
    }
    let results = futures_join(&app, &videos, &users).await;
    assert!(results.iter().all(|s| *s == StatusCode::OK));
    assert_eq!(
        app.count("SELECT COUNT(*) FROM videos WHERE status = 'ready'")
            .await,
        3
    );
}

async fn futures_join(
    app: &TestApp,
    videos: &[(String, Vec<u8>)],
    users: &[&str],
) -> Vec<StatusCode> {
    let a = app.upload_all(users[0], &videos[0].0, &videos[0].1, 1_048_576);
    let b = app.upload_all(users[1], &videos[1].0, &videos[1].1, 1_048_576);
    let c = app.upload_all(users[2], &videos[2].0, &videos[2].1, 1_048_576);
    let (a, b, c) = tokio::join!(a, b, c);
    vec![a.status, b.status, c.status]
}

#[tokio::test]
async fn transient_finalisation_failure_leaves_the_upload_resumable() {
    let (app, store) = flaky_app(1).await;
    let id = vid(40);
    let video = clip();
    assert_eq!(
        app.create_video(ALICE, &id, obs_parent(), &video)
            .await
            .status,
        StatusCode::CREATED
    );
    let failed = app.upload_all(ALICE, &id, &video, 700).await;
    assert_eq!(failed.status, StatusCode::INTERNAL_SERVER_ERROR);

    assert_eq!(
        app.count("SELECT COUNT(*) FROM videos WHERE status = 'uploading'")
            .await,
        1
    );
    assert!(app.part_file(&id).exists());
    let resumed = app.create_video(ALICE, &id, obs_parent(), &video).await;
    assert_eq!(resumed.status, StatusCode::OK);
    assert_eq!(resumed.json()["status"], "uploading");
    assert_eq!(resumed.json()["received_bytes"], video.len());

    let last = video.len() - video.len() % 700;
    let last = if last == video.len() {
        video.len() - 700
    } else {
        last
    };
    let finished = app.put_chunk(ALICE, &id, &video, last, video.len()).await;
    assert_eq!(finished.status, StatusCode::OK);
    assert_eq!(finished.json()["status"], "ready");
    assert_eq!(store.video_puts.load(Ordering::SeqCst), 1);
    assert!(!app.part_file(&id).exists());
    assert!(!stored(&app, &id).is_empty());
}

#[tokio::test]
async fn simultaneous_finalisation_retries_process_the_video_once() {
    let (app, store) = flaky_app(1).await;
    let id = vid(41);
    let video = clip();
    assert_eq!(
        app.create_video(ALICE, &id, obs_parent(), &video)
            .await
            .status,
        StatusCode::CREATED
    );
    assert_eq!(
        app.upload_all(ALICE, &id, &video, 700).await.status,
        StatusCode::INTERNAL_SERVER_ERROR
    );
    let last = ((video.len() - 1) / 700) * 700;
    let (a, b, c) = tokio::join!(
        app.put_chunk(ALICE, &id, &video, last, video.len()),
        app.put_chunk(ALICE, &id, &video, last, video.len()),
        app.put_chunk(ALICE, &id, &video, last, video.len()),
    );
    for r in [&a, &b, &c] {
        assert_eq!(
            r.status,
            StatusCode::OK,
            "{}",
            String::from_utf8_lossy(&r.body)
        );
        assert_eq!(r.json()["status"], "ready");
    }
    assert_eq!(store.video_puts.load(Ordering::SeqCst), 1);
    assert_eq!(
        app.count("SELECT COUNT(*) FROM videos WHERE status = 'ready'")
            .await,
        1
    );
    assert!(app.state.finalize_gates.lock().unwrap().is_empty());
}

#[tokio::test]
async fn permanent_finalisation_failure_still_erases_the_upload() {
    let (app, _store) = flaky_app(0).await;
    let id = vid(42);
    let video = clip();
    let mut bad = video.clone();
    let at = bad.len() - 1;
    bad[at] ^= 0xFF;
    assert_eq!(
        app.create_video_declared(
            ALICE,
            &id,
            obs_parent(),
            bad.len() as u64,
            &sha256_hex(&video)
        )
        .await
        .status,
        StatusCode::CREATED
    );
    let refused = app.upload_all(ALICE, &id, &bad, 700).await;
    assert_eq!(refused.status, StatusCode::UNPROCESSABLE_ENTITY);
    assert_eq!(refused.code(), "upload_checksum_mismatch");
    assert_eq!(app.count("SELECT COUNT(*) FROM videos").await, 0);
    assert!(!app.part_file(&id).exists());
}
