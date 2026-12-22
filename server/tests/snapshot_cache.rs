mod common;

use axum::body::Body;
use axum::http::{Request, StatusCode, header};
use common::{ALICE, TestApp};
use http_body_util::BodyExt;
use tower::ServiceExt;

async fn app_with_snapshot() -> TestApp {
    let dir = tempfile::tempdir().expect("dir");
    let snap = dir.keep().join("snap");
    let app = TestApp::with_args(&[
        "--snapshot-salt",
        "test-salt-test-salt",
        "--snapshot-dir",
        snap.to_str().expect("utf8"),
    ])
    .await;
    app.seed().await;
    sauvbusard_server::snapshot::generate(
        &app.state.pool,
        &app.state.config,
        &app.state.config.snapshot_dir,
    )
    .await
    .expect("snapshot");
    app
}

async fn get(
    app: &TestApp,
    path: &str,
    headers: &[(&str, &str)],
) -> (StatusCode, axum::http::HeaderMap, Vec<u8>) {
    let mut req = Request::builder().uri(path).header(
        header::AUTHORIZATION,
        format!("Bearer {}", app.token(ALICE)),
    );
    for (k, v) in headers {
        req = req.header(*k, *v);
    }
    let res = app
        .router
        .clone()
        .oneshot(req.body(Body::empty()).expect("request"))
        .await
        .expect("response");
    let (parts, body) = res.into_parts();
    (
        parts.status,
        parts.headers,
        body.collect().await.expect("body").to_bytes().to_vec(),
    )
}

#[tokio::test]
async fn snapshot_files_carry_a_strong_etag_and_cache_headers() {
    let app = app_with_snapshot().await;
    let (s, h, body) = get(&app, "/snapshot/codes.csv", &[]).await;
    assert_eq!(s, StatusCode::OK);
    let etag = h[header::ETAG].to_str().expect("etag");
    assert!(etag.starts_with('"') && !etag.starts_with("W/"));
    assert_eq!(
        h[header::CACHE_CONTROL],
        "private, max-age=300, must-revalidate"
    );
    assert_eq!(h[header::ACCEPT_RANGES], "bytes");
    let (_, h2, body2) = get(&app, "/snapshot/codes.csv", &[]).await;
    assert_eq!(h2[header::ETAG], etag);
    assert_eq!(body, body2);
    let (_, other, _) = get(&app, "/snapshot/species.csv", &[]).await;
    assert_ne!(other[header::ETAG], etag);
}

#[tokio::test]
async fn conditional_get_returns_304_until_the_file_changes() {
    let app = app_with_snapshot().await;
    let (_, h, _) = get(&app, "/snapshot/manifest.json", &[]).await;
    let etag = h[header::ETAG].to_str().expect("etag").to_string();
    for value in [
        etag.clone(),
        format!("W/{etag}"),
        format!("\"x\", {etag}"),
        "*".into(),
    ] {
        let (s, h304, body) = get(
            &app,
            "/snapshot/manifest.json",
            &[("if-none-match", &value)],
        )
        .await;
        assert_eq!(s, StatusCode::NOT_MODIFIED, "{value}");
        assert!(body.is_empty());
        assert_eq!(h304[header::ETAG].to_str().expect("etag"), etag);
        assert!(h304.contains_key(header::CACHE_CONTROL));
    }
    let (s, ..) = get(
        &app,
        "/snapshot/manifest.json",
        &[("if-none-match", "\"other\"")],
    )
    .await;
    assert_eq!(s, StatusCode::OK);

    std::fs::write(app.state.config.snapshot_dir.join("manifest.json"), b"{}\n").expect("write");
    let (s, h2, _) = get(&app, "/snapshot/manifest.json", &[("if-none-match", &etag)]).await;
    assert_eq!(s, StatusCode::OK);
    assert_ne!(h2[header::ETAG].to_str().expect("etag"), etag);
}

#[tokio::test]
async fn range_requests_return_partial_content() {
    let app = app_with_snapshot().await;
    let (_, h, full) = get(&app, "/snapshot/codes.csv", &[]).await;
    let len = full.len();
    let (s, h1, body) = get(&app, "/snapshot/codes.csv", &[("range", "bytes=2-9")]).await;
    assert_eq!(s, StatusCode::PARTIAL_CONTENT);
    assert_eq!(body, full[2..=9]);
    assert_eq!(h1[header::CONTENT_RANGE], format!("bytes 2-9/{len}"));
    assert_eq!(h1[header::ETAG], h[header::ETAG]);

    let (s, _, body) = get(&app, "/snapshot/codes.csv", &[("range", "bytes=-5")]).await;
    assert_eq!(
        (s, body.as_slice()),
        (StatusCode::PARTIAL_CONTENT, &full[len - 5..])
    );
    let (s, _, body) = get(
        &app,
        "/snapshot/codes.csv",
        &[("range", &format!("bytes={}-", len - 3))],
    )
    .await;
    assert_eq!(
        (s, body.as_slice()),
        (StatusCode::PARTIAL_CONTENT, &full[len - 3..])
    );
    let (s, _, body) = get(
        &app,
        "/snapshot/codes.csv",
        &[("range", &format!("bytes=0-{}", len + 100))],
    )
    .await;
    assert_eq!((s, body.len()), (StatusCode::PARTIAL_CONTENT, len));

    let (s, hu, _) = get(
        &app,
        "/snapshot/codes.csv",
        &[("range", &format!("bytes={len}-"))],
    )
    .await;
    assert_eq!(s, StatusCode::RANGE_NOT_SATISFIABLE);
    assert_eq!(hu[header::CONTENT_RANGE], format!("bytes */{len}"));

    for junk in ["bytes=a-b", "items=0-1", "bytes=5-2", "bytes=0-1,4-5"] {
        let (s, _, body) = get(&app, "/snapshot/codes.csv", &[("range", junk)]).await;
        assert_eq!((s, body.len()), (StatusCode::OK, len), "{junk}");
    }
}

#[tokio::test]
async fn if_range_honours_the_range_only_for_the_current_etag() {
    let app = app_with_snapshot().await;
    let (_, h, full) = get(&app, "/snapshot/codes.csv", &[]).await;
    let etag = h[header::ETAG].to_str().expect("etag").to_string();
    let (s, _, body) = get(
        &app,
        "/snapshot/codes.csv",
        &[("range", "bytes=0-3"), ("if-range", &etag)],
    )
    .await;
    assert_eq!(
        (s, body.as_slice()),
        (StatusCode::PARTIAL_CONTENT, &full[..4])
    );
    let (s, _, body) = get(
        &app,
        "/snapshot/codes.csv",
        &[("range", "bytes=0-3"), ("if-range", "\"stale\"")],
    )
    .await;
    assert_eq!((s, body), (StatusCode::OK, full.clone()));
    let (s, ..) = get(
        &app,
        "/snapshot/codes.csv",
        &[
            ("range", "bytes=0-3"),
            ("if-range", &etag),
            ("if-none-match", &etag),
        ],
    )
    .await;
    assert_eq!(s, StatusCode::NOT_MODIFIED);
}

#[tokio::test]
async fn ranges_stay_exact_when_the_client_accepts_gzip() {
    let app = app_with_snapshot().await;
    let (_, _, full) = get(&app, "/snapshot/codes.csv", &[]).await;
    let (s, h, body) = get(
        &app,
        "/snapshot/codes.csv",
        &[("range", "bytes=1-4"), ("accept-encoding", "gzip")],
    )
    .await;
    assert_eq!(s, StatusCode::PARTIAL_CONTENT);
    assert!(!h.contains_key(header::CONTENT_ENCODING));
    assert_eq!(body, full[1..=4]);
}
