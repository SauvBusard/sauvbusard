mod common;

use axum::http::{Method, StatusCode};
use chrono::Duration;
use common::*;
use sauvbusard_server::domain::time;
use sauvbusard_server::retention;
use serde_json::{Value, json};
use std::sync::Arc;
use std::sync::atomic::{AtomicUsize, Ordering};
use tokio::io::{AsyncReadExt, AsyncWriteExt};

async fn serve_metrics(body: String) -> (String, Arc<AtomicUsize>) {
    let listener = tokio::net::TcpListener::bind("127.0.0.1:0").await.unwrap();
    let url = format!("http://{}/metrics", listener.local_addr().unwrap());
    let hits = Arc::new(AtomicUsize::new(0));
    let counter = hits.clone();
    tokio::spawn(async move {
        loop {
            let Ok((mut stream, _)) = listener.accept().await else {
                break;
            };
            counter.fetch_add(1, Ordering::SeqCst);
            let mut buf = [0u8; 1024];
            let _ = stream.read(&mut buf).await;
            let response = format!(
                "HTTP/1.0 200 OK\r\nContent-Type: text/plain\r\nContent-Length: {}\r\n\r\n{}",
                body.len(),
                body
            );
            let _ = stream.write_all(response.as_bytes()).await;
        }
    });
    (url, hits)
}

#[tokio::test]
async fn the_summary_counts_every_dashboard_figure() {
    let app = TestApp::seeded().await;
    let (_, reg) = app.register("attente_test").await;
    let pending = reg["user"]["id"].as_str().unwrap().to_string();
    app.register_active("gele_test").await;
    let recent = time::fmt(app.state.clock.now() - Duration::days(1));
    sqlx::query("UPDATE users SET created_at = ?1, last_seen_at = ?1, status_changed_at = ?1, last_sync_at = ?1")
        .bind(recent)
        .execute(&app.state.pool)
        .await
        .unwrap();
    sqlx::query("UPDATE users SET deletion_requested_at = '2026-12-01T00:00:00.000Z', deletion_due_at = '2026-12-29T00:00:00.000Z', deletion_mode = 'anonymise' WHERE pseudonym = 'gele_test'")
        .execute(&app.state.pool)
        .await
        .unwrap();
    app.delete(&format!("/observations/{OBS_PLAIN}"), ALICE)
        .await;
    app.delete(&format!("/nests/{NEST}"), ALICE).await;
    app.insert_photo(&uid(5101), Some(OBS_BOB), None, BOB).await;
    app.insert_video(&uid(5102), OBS_BOB, BOB, 1000, 50).await;
    sqlx::query("INSERT INTO reports (id, reporter_id, target_type, target_id, reason, created_at) VALUES (?, ?, 'observation', ?, 'spam', '2026-12-01T00:00:00.000Z'), (?, ?, 'observation', ?, 'spam', '2026-12-01T00:00:00.000Z')")
        .bind(uid(1)).bind(ALICE).bind(OBS_BOB).bind(uid(2)).bind(COORD).bind(OBS_BOB)
        .execute(&app.state.pool)
        .await
        .unwrap();

    let (s, v) = app.get("/admin/summary", ADMIN).await;
    assert_eq!(s, StatusCode::OK, "{v}");
    assert_eq!(
        v["users_by_status"],
        json!({"pending": 1, "active": 5, "rejected": 0, "suspended": 0})
    );
    assert_eq!(v["pending_count"], 1);
    assert_eq!(v["open_reports"], 1);
    assert_eq!(v["deletion_pending_count"], 1);
    assert_eq!(
        v["dead_counts"],
        json!({"inactive": 0, "pending_stale": 0, "never_synced": 0})
    );
    assert_eq!(v["trash_items"], 2);
    assert_eq!(v["media_bytes"], 100 + 1050);
    assert_eq!(v["media_cap_bytes"], 21_474_836_480u64);
    assert!(v["database_bytes"].as_i64().unwrap() > 0);
    let _ = pending;

    let capless = app.reconfigured(&["--media-storage-max-bytes", "0"]);
    let (_, v) = capless.get("/admin/summary", ADMIN).await;
    assert_eq!(v["media_cap_bytes"], Value::Null);
}

#[tokio::test]
async fn storage_reports_media_split_trash_and_a_ranked_paged_user_list() {
    let app = TestApp::with_args(&["--video-quota-bytes-per-user", "777"]).await;
    app.seed().await;
    app.insert_photo(&uid(5201), Some(OBS_PLAIN), None, ALICE)
        .await;
    app.insert_photo(&uid(5202), None, Some(NEST), ALICE).await;
    app.insert_video(&uid(5203), OBS_BOB, BOB, 4000, 100).await;
    app.insert_video(&uid(5204), OBS_BOB, BOB, 1000, 10).await;
    sqlx::query("UPDATE videos SET status = 'uploading', received_bytes = 300, ready_at = NULL, width = NULL, height = NULL, rotation = NULL, duration_ms = NULL, frame_rate = NULL, codec = NULL WHERE id = ?")
        .bind(uid(5204))
        .execute(&app.state.pool)
        .await
        .unwrap();
    app.delete(&format!("/photos/{}", uid(5201)), ALICE).await;
    app.delete(&format!("/nests/{NEST}"), ALICE).await;

    let (s, v) = app.get("/admin/storage", ADMIN).await;
    assert_eq!(s, StatusCode::OK, "{v}");
    assert_eq!(v["photos_bytes"], 200);
    assert_eq!(v["videos_bytes"], 4000);
    assert_eq!(v["posters_bytes"], 110);
    assert_eq!(v["trash_bytes"], 200);
    assert_eq!(v["uploads_in_progress_bytes"], 300);
    assert_eq!(v["video_quota_bytes_per_user"], 777);
    assert!(v["database_bytes"].as_i64().unwrap() > 0);
    assert!(v["wal_bytes"].is_u64());
    let users = v["users"].as_array().unwrap();
    assert_eq!(users[0]["user_id"], BOB);
    assert_eq!(
        (
            users[0]["photos_bytes"].as_i64(),
            users[0]["videos_bytes"].as_i64(),
            users[0]["trash_bytes"].as_i64()
        ),
        (Some(0), Some(5110), Some(0))
    );
    assert_eq!(users[1]["user_id"], ALICE);
    assert_eq!(users[1]["trash_bytes"], 200);

    let (_, first) = app.get("/admin/storage?limit=1", ADMIN).await;
    assert_eq!(first["users"].as_array().unwrap().len(), 1);
    let cursor = first["next_cursor"].as_str().unwrap();
    let (_, second) = app
        .get(&format!("/admin/storage?limit=1&cursor={cursor}"), ADMIN)
        .await;
    assert_eq!(second["users"][0]["user_id"], ALICE);
    assert_eq!(second["next_cursor"], Value::Null);
}

#[tokio::test]
async fn health_reports_the_build_the_database_the_store_and_the_last_purge() {
    let app = TestApp::seeded().await;
    let (s, v) = app.get("/admin/health", ADMIN).await;
    assert_eq!(s, StatusCode::OK, "{v}");
    let version = v["version"].as_str().unwrap();
    assert!(version.starts_with(env!("CARGO_PKG_VERSION")) && version.contains('+'));
    assert!(time::parse(v["started_at"].as_str().unwrap()).is_some());
    assert_eq!(
        (
            v["database_ok"].clone(),
            v["store_ok"].clone(),
            v["store_kind"].clone()
        ),
        (json!(true), json!(true), json!("fs"))
    );
    assert_eq!(v["last_purge_at"], Value::Null);
    assert_eq!(v["last_snapshot_at"], Value::Null);
    assert_eq!(
        v["backup"],
        json!({"source": "unknown", "last_replicated_at": null})
    );
    assert_eq!(
        std::fs::read_dir(app.dir.path().join("photos"))
            .unwrap()
            .flatten()
            .filter(|e| e.file_name() == "probe")
            .count(),
        1
    );
    assert_eq!(
        std::fs::read_dir(app.dir.path().join("photos/probe"))
            .unwrap()
            .count(),
        0
    );

    let now = app.state.clock.now() + Duration::days(3);
    retention::purge_at(&app.state.pool, app.state.photos.as_ref(), now)
        .await
        .unwrap();
    let (_, v) = app.get("/admin/health", ADMIN).await;
    assert_eq!(v["last_purge_at"], time::fmt(now));

    let out = std::path::PathBuf::from(&app.state.config.snapshot_dir);
    std::fs::create_dir_all(&out).unwrap();
    std::fs::write(
        out.join("manifest.json"),
        r#"{"generated_at":"2026-12-20T03:00:00Z"}"#,
    )
    .unwrap();
    let (_, v) = app.get("/admin/health", ADMIN).await;
    assert_eq!(v["last_snapshot_at"], "2026-12-20T03:00:00.000Z");
    std::fs::remove_file(out.join("manifest.json")).unwrap();
}

#[tokio::test]
async fn health_reads_the_litestream_metrics_once_per_cache_window() {
    let body = "# HELP x\nlitestream_db_size{db=\"a\"} 4096\nlitestream_sync_count{db=\"a\"} 42\nlitestream_sync_error_count{db=\"a\"} 0\nother 1\n".to_string();
    let (url, hits) = serve_metrics(body).await;
    let app = TestApp::with_args(&["--litestream-metrics-url", &url]).await;
    app.seed().await;
    let mut seen = Vec::new();
    for _ in 0..2 {
        let (s, v) = app.get("/admin/health", ADMIN).await;
        assert_eq!(s, StatusCode::OK);
        assert_eq!(v["backup"]["source"], "litestream_metrics");
        seen.push(
            v["backup"]["last_replicated_at"]
                .as_str()
                .unwrap()
                .to_string(),
        );
    }
    assert_eq!(seen[0], seen[1]);
    let age = app.state.clock.now() - time::parse(&seen[0]).unwrap();
    assert!(age < chrono::Duration::seconds(30));
    assert_eq!(hits.load(Ordering::SeqCst), 1);

    let (url, _) = serve_metrics("litestream_db_size 1\n".into()).await;
    let app = TestApp::with_args(&["--litestream-metrics-url", &url]).await;
    app.seed().await;
    let (_, v) = app.get("/admin/health", ADMIN).await;
    assert_eq!(v["backup"]["source"], "unknown");
    let app = TestApp::with_args(&["--litestream-metrics-url", "http://127.0.0.1:1/metrics"]).await;
    app.seed().await;
    let (s, v) = app.get("/admin/health", ADMIN).await;
    assert_eq!(
        (s, v["backup"]["source"].as_str()),
        (StatusCode::OK, Some("unknown"))
    );
}

#[tokio::test]
async fn the_event_log_filters_pages_and_never_exposes_secrets() {
    let app = TestApp::seeded().await;
    let (_, reg) = app.register("journal_test").await;
    let id = reg["user"]["id"].as_str().unwrap().to_string();
    let (s, _) = app
        .put(
            &format!("/admin/users/{id}/status"),
            ADMIN,
            json!({"status": "active"}),
        )
        .await;
    assert_eq!(s, StatusCode::OK);
    let (s, code) = app
        .post(&format!("/admin/users/{id}/reset-code"), ADMIN, json!({}))
        .await;
    assert_eq!(s, StatusCode::CREATED);
    app.delete(&format!("/admin/users/{id}/2fa"), ADMIN).await;

    let (s, v) = app.get("/admin/events", ADMIN).await;
    assert_eq!(s, StatusCode::OK);
    let items = v["items"].as_array().unwrap();
    assert_eq!(items.len(), 3);
    assert_eq!(
        items
            .iter()
            .map(|e| e["action"].as_str().unwrap())
            .collect::<Vec<_>>(),
        vec!["mfa_reset", "reset_code_issued", "user_approved"]
    );
    assert_eq!(items[0]["actor_pseudonym"], "admin_test");
    assert_eq!(
        (
            items[0]["target_type"].as_str(),
            items[0]["target_id"].as_str()
        ),
        (Some("user"), Some(id.as_str()))
    );
    assert_eq!(
        items[2]["detail"],
        json!({"reason": null, "membership_card": "not_required", "role": "observer"})
    );
    assert!(!v.to_string().contains(code["code"].as_str().unwrap()));

    let (_, page) = app.get("/admin/events?limit=2", ADMIN).await;
    let cursor = page["next_cursor"].as_str().unwrap();
    let (_, rest) = app
        .get(&format!("/admin/events?limit=2&cursor={cursor}"), ADMIN)
        .await;
    assert_eq!(
        (
            page["items"].as_array().unwrap().len(),
            rest["items"].as_array().unwrap().len()
        ),
        (2, 1)
    );
    assert_eq!(rest["items"][0]["action"], "user_approved");

    let (_, v) = app
        .get(
            &format!("/admin/events?target_id={id}&actor_id={ADMIN}"),
            ADMIN,
        )
        .await;
    assert_eq!(v["items"].as_array().unwrap().len(), 3);
    let (_, v) = app
        .get(&format!("/admin/events?actor_id={ALICE}"), ADMIN)
        .await;
    assert!(v["items"].as_array().unwrap().is_empty());
    let (_, v) = app.get("/admin/events?target_id=nobody", ADMIN).await;
    assert!(v["items"].as_array().unwrap().is_empty());

    sqlx::query(
        "UPDATE admin_events SET at = '2026-01-10T10:00:00.000Z' WHERE action = 'user_approved'",
    )
    .execute(&app.state.pool)
    .await
    .unwrap();
    let (_, v) = app
        .get("/admin/events?from=2026-01-10&to=2026-01-10", ADMIN)
        .await;
    assert_eq!(v["items"].as_array().unwrap().len(), 1);
    let (_, v) = app.get("/admin/events?to=2026-01-09", ADMIN).await;
    assert!(v["items"].as_array().unwrap().is_empty());
    let (s, _) = app.get("/admin/events?from=yesterday", ADMIN).await;
    assert_eq!(s, StatusCode::UNPROCESSABLE_ENTITY);
    let (s, _) = app.get("/admin/events?limit=0", ADMIN).await;
    assert_eq!(s, StatusCode::UNPROCESSABLE_ENTITY);
}

#[tokio::test]
async fn admin_events_older_than_a_year_are_purged() {
    let app = TestApp::seeded().await;
    app.register_active("vieux_test").await;
    let now = app.state.clock.now();
    for (n, at) in [
        (1, now - Duration::days(366)),
        (2, now - Duration::days(364)),
    ] {
        sqlx::query("INSERT INTO admin_events (id, actor_id, actor_pseudonym, action, target_type, target_id, at) VALUES (?, ?, 'admin_test', 'user_approved', 'user', ?, ?)")
            .bind(uid(n))
            .bind(ADMIN)
            .bind(uid(n))
            .bind(time::fmt(at))
            .execute(&app.state.pool)
            .await
            .unwrap();
    }
    let report = retention::purge_at(&app.state.pool, app.state.photos.as_ref(), now)
        .await
        .unwrap();
    assert_eq!(report.admin_events, 1);
    assert_eq!(app.count("SELECT COUNT(*) FROM admin_events").await, 1);
    let _ = Method::GET;
}
