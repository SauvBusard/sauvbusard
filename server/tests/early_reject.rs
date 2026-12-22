mod common;

use common::media::*;
use common::*;
use sauvbusard_server::routes;
use serde_json::Value;
use std::net::SocketAddr;
use std::time::{Duration, Instant};
use tokio::io::{AsyncReadExt, AsyncWriteExt};
use tokio::net::TcpStream;

async fn listen(app: &TestApp) -> SocketAddr {
    let router = routes::app(app.state.clone());
    let listener = tokio::net::TcpListener::bind("127.0.0.1:0").await.unwrap();
    let addr = listener.local_addr().unwrap();
    tokio::spawn(async move {
        axum::serve(
            listener,
            router.into_make_service_with_connect_info::<SocketAddr>(),
        )
        .await
    });
    addr
}

struct Upload<'a> {
    method: &'a str,
    path: String,
    token: String,
    content_type: String,
    extra: Vec<(&'a str, String)>,
    body: Vec<u8>,
}

impl Upload<'_> {
    fn head(&self, length: usize) -> String {
        let mut head = format!(
            "{} {} HTTP/1.1\r\nHost: test\r\nConnection: close\r\nAuthorization: Bearer {}\r\nContent-Type: {}\r\nContent-Length: {length}\r\n",
            self.method, self.path, self.token, self.content_type
        );
        for (k, v) in &self.extra {
            head.push_str(&format!("{k}: {v}\r\n"));
        }
        head.push_str("\r\n");
        head
    }
}

async fn slow_upload(addr: SocketAddr, up: &Upload<'_>) -> (u16, Value) {
    let mut s = TcpStream::connect(addr).await.unwrap();
    s.write_all(up.head(up.body.len()).as_bytes())
        .await
        .unwrap();
    for chunk in up.body.chunks(16 * 1024) {
        tokio::time::timeout(Duration::from_secs(10), s.write_all(chunk))
            .await
            .expect("write timed out")
            .expect("the server closed the connection before the body was sent");
        tokio::time::sleep(Duration::from_millis(2)).await;
    }
    let mut raw = Vec::new();
    tokio::time::timeout(Duration::from_secs(10), s.read_to_end(&mut raw))
        .await
        .expect("read timed out")
        .expect("response lost");
    let text = String::from_utf8_lossy(&raw).to_string();
    let status = text
        .split_whitespace()
        .nth(1)
        .and_then(|c| c.parse().ok())
        .expect("status line");
    let json = text
        .split_once("\r\n\r\n")
        .and_then(|(_, b)| serde_json::from_str(b.trim()).ok())
        .unwrap_or(Value::Null);
    (status, json)
}

fn padded(len: usize) -> Vec<u8> {
    vec![0xAB; len]
}

fn photo_upload(token: String) -> Upload<'static> {
    let (ct, body) = multipart(
        &[("id", &uid(9001)), ("observation_id", OBS_PLAIN)],
        &[("file", &padded(700 * 1024)), ("thumb", THUMB)],
    );
    Upload {
        method: "POST",
        path: "/api/v1/photos".into(),
        token,
        content_type: ct,
        extra: vec![],
        body,
    }
}

#[tokio::test]
async fn refused_photo_upload_still_gets_its_answer() {
    let app = TestApp::seeded().await;
    app.set_status(BOB, "pending").await;
    let addr = listen(&app).await;
    let (status, json) = slow_upload(addr, &photo_upload(app.token(BOB))).await;
    assert_eq!(status, 403);
    assert_eq!(json["code"], "account_pending");
}

#[tokio::test]
async fn refused_video_creation_still_gets_its_answer() {
    let app = TestApp::seeded().await;
    app.set_status(BOB, "pending").await;
    let addr = listen(&app).await;
    let mut up = photo_upload(app.token(BOB));
    up.path = "/api/v1/videos".into();
    let (status, json) = slow_upload(addr, &up).await;
    assert_eq!(status, 403);
    assert_eq!(json["code"], "account_pending");
}

#[tokio::test]
async fn refused_membership_card_upload_still_gets_its_answer() {
    let app = TestApp::seeded().await;
    let addr = listen(&app).await;
    let (ct, body) = multipart(&[], &[("file", &padded(700 * 1024))]);
    let up = Upload {
        method: "PUT",
        path: "/api/v1/me/membership-card".into(),
        token: app.token(ALICE),
        content_type: ct,
        extra: vec![],
        body,
    };
    let (status, json) = slow_upload(addr, &up).await;
    assert_eq!(status, 409);
    assert_eq!(json["code"], "membership_card_not_expected");
}

#[tokio::test]
async fn refused_video_chunk_still_gets_its_answer() {
    let app = TestApp::seeded().await;
    app.insert_video(&uid(9100), OBS_PLAIN, ALICE, 5_000_000, 100)
        .await;
    let addr = listen(&app).await;
    let len = 600 * 1024;
    let up = Upload {
        method: "PUT",
        path: format!("/api/v1/videos/{}/content", uid(9100)),
        token: app.token(BOB),
        content_type: "application/octet-stream".into(),
        extra: vec![("Content-Range", format!("bytes 0-{}/5000000", len - 1))],
        body: padded(len),
    };
    let (status, json) = slow_upload(addr, &up).await;
    assert_eq!(status, 403);
    assert_eq!(json["code"], "forbidden");
}

#[tokio::test]
async fn oversized_body_is_cut_off_without_reading_it_all() {
    let app = TestApp::seeded().await;
    let addr = listen(&app).await;
    let total: usize = 256 * 1024 * 1024;
    let up = photo_upload(app.token(ALICE));
    let mut s = TcpStream::connect(addr).await.unwrap();
    s.write_all(up.head(total).as_bytes()).await.unwrap();
    let started = Instant::now();
    let chunk = padded(64 * 1024);
    let mut written = 0usize;
    while written < total {
        match tokio::time::timeout(Duration::from_secs(2), s.write_all(&chunk)).await {
            Ok(Ok(())) => written += chunk.len(),
            _ => break,
        }
    }
    assert!(
        written < total / 4,
        "server accepted {written} bytes of an oversized body"
    );
    assert!(started.elapsed() < Duration::from_secs(30));
    let mut raw = Vec::new();
    let _ = tokio::time::timeout(Duration::from_secs(10), s.read_to_end(&mut raw)).await;
    if !raw.is_empty() {
        assert!(String::from_utf8_lossy(&raw).starts_with("HTTP/1.1 413"));
    }
}
