mod common;

use axum::http::{HeaderMap, Method, StatusCode};
use chrono::{Duration, Utc};
use clap::Parser;
use common::media::{
    contains, exif, gray, insert_after_soi, multipart, sha256_hex, with_orientation,
};
use common::*;
use sauvbusard_server::config::Cli;
use sauvbusard_server::domain::time;
use sauvbusard_server::photos::MEMBERSHIP_CARD_PREFIX;
use sauvbusard_server::{cli, db, retention, seed};
use serde_json::{Value, json};
use std::io::Write;
use std::sync::{Arc, Mutex};

const GPS: &[u8] = b"SECRET-GPS";
const MINE: &str = "/api/v1/me/membership-card";
const SALT: &str = "test-salt-test-salt";

fn card_jpeg(width: u32, height: u32) -> Vec<u8> {
    insert_after_soi(&gray(width, height), &exif(1, GPS))
}

async fn required_app() -> TestApp {
    let app = TestApp::with_args(&[
        "--registration-requires-membership-card",
        "true",
        "--snapshot-salt",
        SALT,
    ])
    .await;
    app.seed().await;
    app
}

struct Member {
    id: String,
    token: String,
    pseudonym: String,
}

async fn signup(app: &TestApp, pseudonym: &str) -> Member {
    let (s, v) = app.register(pseudonym).await;
    assert_eq!(s, StatusCode::CREATED);
    Member {
        id: v["user"]["id"].as_str().unwrap().to_string(),
        token: v["access_token"].as_str().unwrap().to_string(),
        pseudonym: pseudonym.to_string(),
    }
}

async fn upload(app: &TestApp, token: &str, file: &[u8]) -> (StatusCode, HeaderMap, Value) {
    let (ct, body) = multipart(&[], &[("file", file)]);
    let (s, h, bytes) = app
        .send_raw(Method::PUT, MINE, Some(token), Some((ct, body)))
        .await;
    (s, h, serde_json::from_slice(&bytes).unwrap_or(Value::Null))
}

async fn send_card(app: &TestApp, m: &Member) -> String {
    let (s, _, v) = upload(app, &m.token, &card_jpeg(320, 200)).await;
    assert_eq!(s, StatusCode::OK, "{v}");
    card_key(app, &m.id).await.expect("key")
}

async fn objects(app: &TestApp) -> Vec<String> {
    app.state
        .photos
        .list(MEMBERSHIP_CARD_PREFIX)
        .await
        .unwrap()
        .into_iter()
        .map(|o| o.key)
        .collect()
}

async fn exists(app: &TestApp, key: &str) -> bool {
    app.state.photos.get(key).await.unwrap().is_some()
}

async fn card_key(app: &TestApp, id: &str) -> Option<String> {
    sqlx::query_scalar("SELECT membership_card_key FROM users WHERE id = ?")
        .bind(id)
        .fetch_one(&app.state.pool)
        .await
        .unwrap()
}

async fn card_state(app: &TestApp, id: &str) -> String {
    sqlx::query_scalar("SELECT membership_card_state FROM users WHERE id = ?")
        .bind(id)
        .fetch_one(&app.state.pool)
        .await
        .unwrap()
}

async fn approve(app: &TestApp, id: &str) -> (StatusCode, Value) {
    app.put(
        &format!("/admin/users/{id}/status"),
        ADMIN,
        json!({"status": "active"}),
    )
    .await
}

async fn request_card(app: &TestApp, id: &str, reason: &str) -> (StatusCode, Value) {
    app.post(
        &format!("/admin/users/{id}/membership-card/request"),
        ADMIN,
        json!({"reason": reason}),
    )
    .await
}

async fn purge_at_clock(app: &TestApp) -> retention::Report {
    retention::purge_at(
        &app.state.pool,
        app.state.photos.as_ref(),
        app.state.clock.now(),
    )
    .await
    .unwrap()
}

fn ago(days: i64) -> String {
    time::fmt(Utc::now() - Duration::days(days))
}

async fn set(app: &TestApp, id: &str, assignments: &str, value: &str) {
    sqlx::query(sqlx::AssertSqlSafe(format!(
        "UPDATE users SET {assignments} WHERE id = ?"
    )))
    .bind(value)
    .bind(id)
    .execute(&app.state.pool)
    .await
    .unwrap();
}

fn assert_clean(label: &str, body: &[u8], secrets: &[&str]) {
    for s in secrets {
        assert!(!contains(body, s.as_bytes()), "{label} leaks {s}");
    }
    for needle in [&b"membership-cards"[..], b"/9j/", &[0xFF, 0xD8, 0xFF, 0xE0]] {
        assert!(
            !contains(body, needle),
            "{label} leaks {}",
            String::from_utf8_lossy(needle)
        );
    }
}

#[tokio::test]
async fn reference_exposes_the_card_policy() {
    let defaults = Cli::try_parse_from([
        "sauvbusard-server",
        "--jwt-secret",
        SECRET,
        "--privacy-contact-email",
        "privacy@example.test",
    ])
    .unwrap();
    assert!(defaults.config.registration_requires_membership_card);
    assert_eq!(defaults.config.privacy_policy_version, "2026-12-25");

    let app = required_app().await;
    let (s, _, v) = app.anon(Method::GET, "/reference", None).await;
    assert_eq!(s, StatusCode::OK);
    let card = &v["membership_card"];
    assert_eq!(card["required"], true);
    assert_eq!(card["max_bytes"], 1_572_864);
    assert_eq!(card["max_long_side"], 2048);
    assert_eq!(card["min_short_side"], 64);
    let reasons: Vec<&str> = card["resubmit_reasons"]
        .as_array()
        .unwrap()
        .iter()
        .map(|r| r["code"].as_str().unwrap())
        .collect();
    assert_eq!(reasons, ["unreadable", "invalid", "expired"]);
    assert_eq!(
        card["resubmit_reasons"][0]["label_fr"],
        "Carte illisible (floue, coupée ou avec un reflet)"
    );

    let off = TestApp::new().await;
    let (_, _, v) = off.anon(Method::GET, "/reference", None).await;
    assert_eq!(v["membership_card"]["required"], false);
}

#[tokio::test]
async fn registration_sets_the_initial_card_state() {
    let app = required_app().await;
    let (s, v) = app.register("carte_a").await;
    assert_eq!(s, StatusCode::CREATED);
    assert_eq!(v["user"]["membership_card"]["state"], "missing");
    assert_eq!(v["user"]["membership_card"]["submitted_at"], Value::Null);
    let token = v["access_token"].as_str().unwrap();
    let (_, _, me) = app.bearer(Method::GET, "/me", token, None).await;
    assert_eq!(me["membership_card"]["state"], "missing");

    let off = TestApp::new().await;
    let (_, v) = off.register("carte_b").await;
    assert_eq!(v["user"]["membership_card"]["state"], "not_required");

    off.seed().await;
    assert_eq!(
        off.count("SELECT COUNT(*) FROM users WHERE membership_card_state <> 'not_required' AND id <> (SELECT id FROM users WHERE pseudonym = 'carte_b')")
            .await,
        0
    );
}

#[tokio::test]
async fn create_admin_account_does_not_require_a_card() {
    let app = TestApp::with_args(&["--registration-requires-membership-card", "true"]).await;
    let db = format!("sqlite://{}/test.db", app.dir.path().display());
    let photos = format!("{}/photos", app.dir.path().display());
    let args = [
        "sauvbusard-server",
        "--database-url",
        &db,
        "--photo-dir",
        &photos,
        "--account-secrets-key",
        ACCOUNT_KEY,
        "create-admin",
        "--pseudonym",
        "premier_admin",
        "--password",
        "premier-mot-de-passe-1",
    ];
    cli::run(Cli::try_parse_from(args).unwrap()).await.unwrap();
    assert_eq!(
        app.count("SELECT COUNT(*) FROM users WHERE pseudonym = 'premier_admin' AND membership_card_state = 'not_required' AND status = 'active'")
            .await,
        1
    );
}

#[tokio::test]
async fn migration_0013_keeps_existing_rows_and_marks_accounts_not_required() {
    let dir = tempfile::tempdir().unwrap();
    let pool = db::connect(&format!("sqlite://{}/old.db", dir.path().display()))
        .await
        .unwrap();
    sqlx::migrate!("./migrations")
        .run_to(12, &pool)
        .await
        .unwrap();
    for (id, name) in [("u1", "ancien_un"), ("u2", "ancien_deux")] {
        sqlx::query("INSERT INTO users (id, pseudonym, password_hash, status, created_at, updated_at, last_seen_at) VALUES (?, ?, 'x', 'active', '2026-01-01T00:00:00.000Z', '2026-01-01T00:00:00.000Z', '2026-01-01T00:00:00.000Z')")
            .bind(id)
            .bind(name)
            .execute(&pool)
            .await
            .unwrap();
    }
    sqlx::query("INSERT INTO account_events (id, user_id, kind, actor_id, at, reason, target_type, target_id) VALUES ('e1', 'u1', 'content_moderated', 'u2', '2026-02-01T00:00:00.000Z', 'spam', 'observation', 'o1'), ('e2', 'u1', 'registered', NULL, '2026-01-01T00:00:00.000Z', NULL, NULL, NULL)")
        .execute(&pool)
        .await
        .unwrap();
    sqlx::query("INSERT INTO admin_events (id, actor_id, actor_pseudonym, action, target_type, target_id, detail, at) VALUES ('a1', 'u2', 'ancien_deux', 'user_approved', 'user', 'u1', '{\"reason\":null}', '2026-02-01T00:00:00.000Z'), ('a2', 'u2', 'ancien_deux', 'snapshot_refreshed', 'snapshot', 'x', '{}', '2026-02-02T00:00:00.000Z')")
        .execute(&pool)
        .await
        .unwrap();

    db::migrate(&pool).await.unwrap();

    let states: Vec<String> = sqlx::query_scalar("SELECT membership_card_state FROM users")
        .fetch_all(&pool)
        .await
        .unwrap();
    assert_eq!(states, ["not_required", "not_required"]);
    type EventRow = (
        String,
        String,
        Option<String>,
        Option<String>,
        Option<String>,
    );
    let events: Vec<EventRow> = sqlx::query_as(
        "SELECT id, kind, reason, target_id, membership_card_reason FROM account_events ORDER BY id",
    )
    .fetch_all(&pool)
    .await
    .unwrap();
    assert_eq!(
        events,
        [
            (
                "e1".into(),
                "content_moderated".into(),
                Some("spam".into()),
                Some("o1".into()),
                None
            ),
            ("e2".into(), "registered".into(), None, None, None)
        ]
    );
    let admin: Vec<(String, String, String)> =
        sqlx::query_as("SELECT id, action, detail FROM admin_events ORDER BY id")
            .fetch_all(&pool)
            .await
            .unwrap();
    assert_eq!(
        admin,
        [
            (
                "a1".into(),
                "user_approved".into(),
                "{\"reason\":null}".into()
            ),
            ("a2".into(), "snapshot_refreshed".into(), "{}".into())
        ]
    );
    for index in [
        "account_events_user",
        "admin_events_at",
        "admin_events_target",
    ] {
        let n: i64 = sqlx::query_scalar(
            "SELECT COUNT(*) FROM sqlite_master WHERE type = 'index' AND name = ?",
        )
        .bind(index)
        .fetch_one(&pool)
        .await
        .unwrap();
        assert_eq!(n, 1, "{index}");
    }
    let violations: Vec<(String, i64, String, i64)> = sqlx::query_as("PRAGMA foreign_key_check")
        .fetch_all(&pool)
        .await
        .unwrap();
    assert!(violations.is_empty());
    for (table, column, value) in [
        ("account_events", "kind", "membership_card_requested"),
        ("admin_events", "action", "membership_card_viewed"),
        ("admin_events", "action", "membership_card_verified"),
        ("admin_events", "action", "membership_card_requested"),
    ] {
        let sql = if table == "account_events" {
            format!(
                "INSERT INTO account_events (id, user_id, kind, at, membership_card_reason) VALUES ('n{value}', 'u1', '{value}', '2026-03-01T00:00:00.000Z', 'expired')"
            )
        } else {
            format!(
                "INSERT INTO admin_events (id, actor_id, actor_pseudonym, {column}, target_type, target_id, at) VALUES ('n{value}', 'u2', 'x', '{value}', 'user', 'u1', '2026-03-01T00:00:00.000Z')"
            )
        };
        sqlx::query(sqlx::AssertSqlSafe(sql))
            .execute(&pool)
            .await
            .unwrap_or_else(|e| panic!("{value}: {e}"));
    }
    assert!(
        sqlx::query("UPDATE users SET membership_card_state = 'bogus' WHERE id = 'u1'")
            .execute(&pool)
            .await
            .is_err()
    );
}

#[tokio::test]
async fn upload_stores_one_sanitised_object_under_a_random_key() {
    let app = required_app().await;
    let (ct, body) = multipart(&[], &[("file", &card_jpeg(320, 200))]);
    let (s, _, _) = app
        .send_raw(Method::PUT, MINE, None, Some((ct, body)))
        .await;
    assert_eq!(s, StatusCode::UNAUTHORIZED);

    let m = signup(&app, "carte_c").await;
    let other = signup(&app, "carte_d").await;
    let sent = card_jpeg(320, 200);
    assert!(contains(&sent, GPS) && contains(&sent, b"Exif"));
    let (s, _, v) = upload(&app, &m.token, &sent).await;
    assert_eq!(s, StatusCode::OK);
    assert_eq!(v["state"], "submitted");
    assert!(v["submitted_at"].is_string());
    assert_eq!(v["resubmit_reason"], Value::Null);
    assert_eq!(v["verified_at"], Value::Null);

    let keys = objects(&app).await;
    assert_eq!(keys.len(), 1);
    let name = keys[0]
        .strip_prefix(MEMBERSHIP_CARD_PREFIX)
        .unwrap()
        .strip_suffix(".jpg")
        .unwrap();
    assert_eq!(name.len(), 64);
    assert!(
        name.bytes()
            .all(|b| b.is_ascii_digit() || (b'a'..=b'f').contains(&b))
    );
    let stored = app.state.photos.get(&keys[0]).await.unwrap().unwrap();
    assert!(!contains(&stored, GPS));
    assert!(!contains(&stored, b"Exif"));
    assert!(!contains(&stored, &[0xFF, 0xE1]));
    assert_eq!(&stored[..2], &[0xFF, 0xD8]);

    send_card(&app, &other).await;
    let other_key = card_key(&app, &other.id).await.unwrap();
    assert_ne!(other_key, keys[0]);
    for (key, member) in [(&keys[0], &m), (&other_key, &other)] {
        let plain_id = member.id.replace('-', "");
        for guess in [
            member.id.clone(),
            plain_id.clone(),
            member.pseudonym.clone(),
            sha256_hex(member.id.as_bytes()),
            sha256_hex(plain_id.as_bytes()),
            sha256_hex(member.pseudonym.as_bytes()),
        ] {
            assert!(!key.contains(&guess), "{key} derives from {guess}");
        }
    }
}

#[tokio::test]
async fn refused_uploads_write_nothing() {
    let app = required_app().await;
    let m = signup(&app, "carte_e").await;
    let png = [&b"\x89PNG\r\n\x1a\n"[..], &[0u8; 400]].concat();
    let cases: Vec<(Vec<u8>, StatusCode, &str)> = vec![
        (
            vec![0xFF; 1_572_865],
            StatusCode::PAYLOAD_TOO_LARGE,
            "media_too_large",
        ),
        (
            vec![0xFF; 2 * 1024 * 1024 + 16],
            StatusCode::PAYLOAD_TOO_LARGE,
            "payload_too_large",
        ),
        (
            png,
            StatusCode::UNPROCESSABLE_ENTITY,
            "media_unsupported_format",
        ),
        (
            gray(40, 30),
            StatusCode::UNPROCESSABLE_ENTITY,
            "media_dimensions_exceeded",
        ),
        (
            with_orientation(&gray(320, 200), 6),
            StatusCode::UNPROCESSABLE_ENTITY,
            "media_orientation_not_applied",
        ),
    ];
    for (file, status, code) in cases {
        let (s, _, v) = upload(&app, &m.token, &file).await;
        assert_eq!((s, v["code"].as_str()), (status, Some(code)), "{code}");
        assert!(objects(&app).await.is_empty(), "{code}");
        assert_eq!(card_state(&app, &m.id).await, "missing");
    }
    let (ct, body) = multipart(&[("note", "x")], &[]);
    let (s, _, bytes) = app
        .send_raw(Method::PUT, MINE, Some(&m.token), Some((ct, body)))
        .await;
    let v: Value = serde_json::from_slice(&bytes).unwrap();
    assert_eq!(
        (s, v["code"].as_str()),
        (StatusCode::UNPROCESSABLE_ENTITY, Some("validation"))
    );
    assert_eq!(v["errors"][0]["field"], "file");
    assert!(objects(&app).await.is_empty());

    let (s, _, v) = upload(&app, &app.token(ALICE), &card_jpeg(320, 200)).await;
    assert_eq!(
        (s, v["code"].as_str()),
        (StatusCode::CONFLICT, Some("membership_card_not_expected"))
    );
    for status in ["rejected", "suspended"] {
        let blocked = signup(&app, &format!("carte_{status}")).await;
        app.set_status(&blocked.id, status).await;
        let (s, _, v) = upload(&app, &blocked.token, &card_jpeg(320, 200)).await;
        assert_eq!(
            (s, v["code"].as_str()),
            (
                StatusCode::FORBIDDEN,
                Some(format!("account_{status}").as_str())
            )
        );
    }
    assert!(objects(&app).await.is_empty());
}

#[tokio::test]
async fn the_eleventh_upload_in_an_hour_is_rate_limited() {
    let app = required_app().await;
    let m = signup(&app, "carte_f").await;
    for _ in 0..10 {
        let (s, _, _) = upload(&app, &m.token, &card_jpeg(320, 200)).await;
        assert_eq!(s, StatusCode::OK);
    }
    let (s, h, v) = upload(&app, &m.token, &card_jpeg(320, 200)).await;
    assert_eq!(
        (s, v["code"].as_str()),
        (StatusCode::TOO_MANY_REQUESTS, Some("rate_limited"))
    );
    assert!(h.contains_key("retry-after"));
    assert_eq!(objects(&app).await.len(), 1);
}

#[tokio::test]
async fn replacing_deletes_the_previous_object_and_flags_an_active_account_for_review() {
    let app = required_app().await;
    let m = signup(&app, "carte_g").await;
    let first = send_card(&app, &m).await;
    let (s, _, _) = upload(&app, &m.token, &card_jpeg(330, 210)).await;
    assert_eq!(s, StatusCode::OK);
    let second = card_key(&app, &m.id).await.unwrap();
    assert_ne!(first, second);
    assert_eq!(objects(&app).await, std::slice::from_ref(&second));
    assert!(!exists(&app, &first).await);
    let (s, _, bytes) = app.send_raw(Method::GET, MINE, Some(&m.token), None).await;
    assert_eq!(s, StatusCode::OK);
    assert_eq!(
        bytes,
        app.state
            .photos
            .get(&second)
            .await
            .unwrap()
            .unwrap()
            .to_vec()
    );

    let (s, v) = approve(&app, &m.id).await;
    assert_eq!(s, StatusCode::OK);
    assert_eq!(v["membership_card"]["state"], "verified");
    let verified_at = v["membership_card"]["verified_at"].clone();
    assert!(verified_at.is_string());
    let (_, summary) = app.get("/admin/summary", ADMIN).await;
    assert_eq!(summary["membership_cards_to_review"], 0);

    let (s, _, v) = upload(&app, &m.token, &card_jpeg(340, 220)).await;
    assert_eq!(s, StatusCode::OK);
    assert_eq!(v["state"], "submitted");
    assert_eq!(v["verified_at"], verified_at);
    let (_, me) = app.get("/me", &m.id).await;
    assert_eq!(me["status"], "active");
    assert_eq!(objects(&app).await.len(), 1);
    assert!(!exists(&app, &second).await);
    let (_, summary) = app.get("/admin/summary", ADMIN).await;
    assert_eq!(summary["membership_cards_to_review"], 1);
    let (_, storage) = app.get("/admin/storage", ADMIN).await;
    assert!(storage["membership_cards_bytes"].as_i64().unwrap() > 0);
    let (_, list) = app
        .get(
            "/admin/users?status=active&membership_card=submitted",
            ADMIN,
        )
        .await;
    assert_eq!(list["items"].as_array().unwrap().len(), 1);

    let (s, v) = app
        .post(
            &format!("/admin/users/{}/membership-card/verify", m.id),
            ADMIN,
            json!({}),
        )
        .await;
    assert_eq!(s, StatusCode::OK);
    assert_eq!(v["membership_card"]["state"], "verified");
    assert_eq!(v["membership_card"]["verified_by_pseudonym"], "admin_test");
    assert_eq!(
        app.count("SELECT COUNT(*) FROM admin_events WHERE action = 'membership_card_verified' AND detail = '{}'")
            .await,
        1
    );
    let (s, _) = app
        .post(
            &format!("/admin/users/{}/membership-card/verify", m.id),
            ADMIN,
            json!({}),
        )
        .await;
    assert_eq!(s, StatusCode::UNPROCESSABLE_ENTITY);
    let (s, _) = app
        .post(
            &format!("/admin/users/{ADMIN}/membership-card/verify"),
            ADMIN,
            json!({}),
        )
        .await;
    assert_eq!(s, StatusCode::FORBIDDEN);
    let pending = signup(&app, "carte_h").await;
    send_card(&app, &pending).await;
    let (s, _) = app
        .post(
            &format!("/admin/users/{}/membership-card/verify", pending.id),
            ADMIN,
            json!({}),
        )
        .await;
    assert_eq!(s, StatusCode::UNPROCESSABLE_ENTITY);
}

#[tokio::test]
async fn only_admins_with_a_two_factor_session_read_a_card_and_each_read_is_audited() {
    let app = required_app().await;
    let m = signup(&app, "carte_i").await;
    let key = send_card(&app, &m).await;
    let path = format!("/api/v1/admin/users/{}/membership-card", m.id);
    let expect = |label: &str, s: StatusCode, v: &Value, status: StatusCode, code: &str| {
        assert_eq!((s, v["code"].as_str()), (status, Some(code)), "{label}");
    };

    let (s, _, _) = app.send_raw(Method::GET, &path, None, None).await;
    assert_eq!(s, StatusCode::UNAUTHORIZED);
    for (label, token, code) in [
        ("observer", app.token(ALICE), "forbidden"),
        ("sector responsible", app.token(COORD), "forbidden"),
        (
            "admin without 2fa",
            app.token_without_mfa(ADMIN),
            "mfa_enrolment_required",
        ),
    ] {
        let (s, _, v) = app.send(Method::GET, &path, Some(&token), None).await;
        expect(label, s, &v, StatusCode::FORBIDDEN, code);
    }
    let (s, _, v) = app.send(Method::GET, &path, Some(&m.token), None).await;
    expect(
        "pending account",
        s,
        &v,
        StatusCode::FORBIDDEN,
        "account_pending",
    );
    assert_eq!(
        app.count("SELECT COUNT(*) FROM admin_events WHERE action = 'membership_card_viewed'")
            .await,
        0
    );

    let admin = app.token(ADMIN);
    let stored = app.state.photos.get(&key).await.unwrap().unwrap().to_vec();
    for n in 1..=2 {
        let (s, h, bytes) = app.send_raw(Method::GET, &path, Some(&admin), None).await;
        assert_eq!(s, StatusCode::OK);
        assert_eq!(bytes, stored);
        for (name, value) in [
            ("content-type", "image/jpeg"),
            ("cache-control", "no-store"),
            ("content-disposition", "inline"),
            ("x-content-type-options", "nosniff"),
            ("referrer-policy", "no-referrer"),
        ] {
            assert_eq!(h[name], value, "{name}");
        }
        assert_eq!(
            app.count("SELECT COUNT(*) FROM admin_events WHERE action = 'membership_card_viewed'")
                .await,
            n
        );
    }
    let detail: Vec<(String, String, String, String)> = sqlx::query_as(
        "SELECT detail, target_type, target_id, actor_id FROM admin_events WHERE action = 'membership_card_viewed'",
    )
    .fetch_all(&app.state.pool)
    .await
    .unwrap();
    assert!(
        detail
            .iter()
            .all(|d| d.0 == "{}" && d.1 == "user" && d.2 == m.id && d.3 == ADMIN)
    );

    let (s, h, bytes) = app.send_raw(Method::GET, MINE, Some(&m.token), None).await;
    assert_eq!(s, StatusCode::OK);
    assert_eq!(bytes, stored);
    assert_eq!(h["cache-control"], "no-store");
    assert_eq!(
        app.count("SELECT COUNT(*) FROM admin_events WHERE action = 'membership_card_viewed'")
            .await,
        2
    );

    let (s, _, _) = app
        .send_raw(
            Method::GET,
            &format!("/api/v1/admin/users/{ALICE}/membership-card"),
            Some(&admin),
            None,
        )
        .await;
    assert_eq!(s, StatusCode::NOT_FOUND);
    let (s, _, _) = app
        .send_raw(Method::GET, MINE, Some(&app.token(ALICE)), None)
        .await;
    assert_eq!(s, StatusCode::NOT_FOUND);
    assert_eq!(
        app.count("SELECT COUNT(*) FROM admin_events WHERE action = 'membership_card_viewed'")
            .await,
        2
    );
}

#[tokio::test]
async fn approval_requires_a_card_when_the_option_is_on() {
    let app = required_app().await;
    let missing = signup(&app, "carte_j").await;
    let requested = signup(&app, "carte_k").await;
    let submitted = signup(&app, "carte_l").await;
    let rejected = signup(&app, "carte_m").await;
    let key = send_card(&app, &requested).await;
    send_card(&app, &submitted).await;
    send_card(&app, &rejected).await;
    assert_eq!(
        request_card(&app, &requested.id, "unreadable").await.0,
        StatusCode::OK
    );

    let (s, v) = approve(&app, &missing.id).await;
    assert_eq!(
        (s, v["code"].as_str()),
        (StatusCode::CONFLICT, Some("membership_card_missing"))
    );
    assert_eq!(app.status_of(&missing.id).await, "pending");
    let (s, v) = approve(&app, &requested.id).await;
    assert_eq!(
        (s, v["code"].as_str()),
        (StatusCode::CONFLICT, Some("membership_card_missing"))
    );
    assert_eq!(app.status_of(&requested.id).await, "pending");
    assert!(exists(&app, &key).await);

    let (s, v) = app
        .post(
            "/admin/users/bulk",
            ADMIN,
            json!({"action": "approve", "user_ids": [missing.id, submitted.id, requested.id]}),
        )
        .await;
    assert_eq!(s, StatusCode::OK);
    let results = v["results"].as_array().unwrap();
    assert_eq!(results[0]["ok"], false);
    assert_eq!(results[0]["error"]["code"], "membership_card_missing");
    assert_eq!(results[1]["ok"], true);
    assert_eq!(results[2]["error"]["code"], "membership_card_missing");
    assert_eq!(app.status_of(&submitted.id).await, "active");
    assert_eq!(card_state(&app, &submitted.id).await, "verified");
    let (_, u) = app
        .get(&format!("/admin/users/{}", submitted.id), ADMIN)
        .await;
    assert_eq!(u["membership_card"]["verified_by_pseudonym"], "admin_test");
    assert_eq!(u["membership_card"]["file_stored"], true);
    assert!(exists(&app, &card_key(&app, &submitted.id).await.unwrap()).await);
    let detail: String = sqlx::query_scalar(
        "SELECT detail FROM admin_events WHERE action = 'user_approved' AND target_id = ?",
    )
    .bind(&submitted.id)
    .fetch_one(&app.state.pool)
    .await
    .unwrap();
    let detail: Value = serde_json::from_str(&detail).unwrap();
    assert_eq!(detail["membership_card"], "verified");
    assert!(!detail.to_string().contains("membership-cards"));

    let rejected_key = card_key(&app, &rejected.id).await.unwrap();
    let (s, v) = app
        .put(
            &format!("/admin/users/{}/status", rejected.id),
            ADMIN,
            json!({"status": "rejected", "reason": "Carte non conforme"}),
        )
        .await;
    assert_eq!(
        (s, v["status"].as_str()),
        (StatusCode::OK, Some("rejected"))
    );
    assert!(exists(&app, &rejected_key).await);
    assert_eq!(card_state(&app, &rejected.id).await, "submitted");
    let (s, v) = approve(&app, &rejected.id).await;
    assert_eq!(
        (s, v["membership_card"]["state"].as_str()),
        (StatusCode::OK, Some("verified"))
    );
    assert!(exists(&app, &rejected_key).await);
}

#[tokio::test]
async fn approval_without_the_option_clears_a_missing_card() {
    let app = required_app().await;
    let missing = signup(&app, "carte_n").await;
    let requested_without_file = signup(&app, "carte_o").await;
    sqlx::query("UPDATE users SET membership_card_state = 'requested', membership_card_resubmit_reason = 'expired' WHERE id = ?")
        .bind(&requested_without_file.id)
        .execute(&app.state.pool)
        .await
        .unwrap();
    let off = app.reconfigured(&[]);
    let (s, v) = off
        .put(
            &format!("/admin/users/{}/status", missing.id),
            ADMIN,
            json!({"status": "active"}),
        )
        .await;
    assert_eq!(s, StatusCode::OK, "{v}");
    assert_eq!(v["status"], "active");
    assert_eq!(v["membership_card"]["state"], "not_required");
    let detail: String = sqlx::query_scalar(
        "SELECT detail FROM admin_events WHERE action = 'user_approved' AND target_id = ?",
    )
    .bind(&missing.id)
    .fetch_one(&off.state.pool)
    .await
    .unwrap();
    assert_eq!(
        serde_json::from_str::<Value>(&detail).unwrap()["membership_card"],
        "not_required"
    );
    let (s, v) = off
        .put(
            &format!("/admin/users/{}/status", requested_without_file.id),
            ADMIN,
            json!({"status": "active"}),
        )
        .await;
    assert_eq!(
        (s, v["membership_card"]["state"].as_str()),
        (StatusCode::OK, Some("not_required"))
    );
}

#[tokio::test]
async fn requesting_a_new_card_keeps_the_file_and_the_account_status() {
    let app = required_app().await;
    let pending = signup(&app, "carte_p").await;
    let key = send_card(&app, &pending).await;

    let (s, v) = request_card(&app, &pending.id, "expired").await;
    assert_eq!(s, StatusCode::OK);
    assert_eq!(v["status"], "pending");
    assert_eq!(v["membership_card"]["state"], "requested");
    assert_eq!(v["membership_card"]["resubmit_reason"], "expired");
    assert_eq!(v["membership_card"]["file_stored"], true);
    assert!(v["membership_card"]["requested_at"].is_string());
    assert!(exists(&app, &key).await);
    let (_, _, events) = app
        .bearer(Method::GET, "/me/security-events", &pending.token, None)
        .await;
    let item = events
        .as_array()
        .unwrap()
        .iter()
        .find(|e| e["kind"] == "membership_card_requested")
        .expect("event");
    assert_eq!(item["membership_card_reason"], "expired");
    let detail: String = sqlx::query_scalar(
        "SELECT detail FROM admin_events WHERE action = 'membership_card_requested'",
    )
    .fetch_one(&app.state.pool)
    .await
    .unwrap();
    assert_eq!(detail, "{\"reason\":\"expired\"}");
    let (s, v) = approve(&app, &pending.id).await;
    assert_eq!(
        (s, v["code"].as_str()),
        (StatusCode::CONFLICT, Some("membership_card_missing"))
    );
    let (_, me) = app.get("/me", &pending.id).await;
    assert_eq!(me["membership_card"]["resubmit_reason"], "expired");
    let (s, _, v) = upload(&app, &pending.token, &card_jpeg(320, 200)).await;
    assert_eq!(
        (s, v["state"].as_str(), v["resubmit_reason"].clone()),
        (StatusCode::OK, Some("submitted"), Value::Null)
    );
    assert!(!exists(&app, &key).await);
    assert_eq!(approve(&app, &pending.id).await.0, StatusCode::OK);

    let (s, v) = request_card(&app, &pending.id, "invalid").await;
    assert_eq!(
        (
            s,
            v["status"].as_str(),
            v["membership_card"]["state"].as_str()
        ),
        (StatusCode::OK, Some("active"), Some("requested"))
    );
    let (s, _) = app.get("/observations", &pending.id).await;
    assert_eq!(s, StatusCode::OK);
    let (_, summary) = app.get("/admin/summary", ADMIN).await;
    assert_eq!(summary["membership_cards_to_review"], 0);

    for status in ["rejected", "suspended"] {
        let m = signup(&app, &format!("carte_q{status}")).await;
        app.set_status(&m.id, status).await;
        assert_eq!(
            request_card(&app, &m.id, "invalid").await.0,
            StatusCode::UNPROCESSABLE_ENTITY
        );
    }
    let other = signup(&app, "carte_r").await;
    for reason in ["unknown", ""] {
        assert_eq!(
            request_card(&app, &other.id, reason).await.0,
            StatusCode::UNPROCESSABLE_ENTITY
        );
    }
    let (s, _) = app
        .post(
            &format!(
                "/admin/users/{other}/membership-card/request",
                other = other.id
            ),
            ADMIN,
            json!({}),
        )
        .await;
    assert_eq!(s, StatusCode::UNPROCESSABLE_ENTITY);
    assert_eq!(
        request_card(&app, ADMIN, "invalid").await.0,
        StatusCode::FORBIDDEN
    );
    assert_eq!(
        request_card(&app, &uid(999), "invalid").await.0,
        StatusCode::NOT_FOUND
    );
    let (s, _, _) = app
        .send(
            Method::POST,
            &format!("/api/v1/admin/users/{}/membership-card/request", other.id),
            Some(&app.token(COORD)),
            Some(json!({"reason": "invalid"})),
        )
        .await;
    assert_eq!(s, StatusCode::FORBIDDEN);
}

async fn assert_erased_by(label: &str, trigger: impl AsyncFnOnce(&TestApp, &Member)) {
    let app = required_app().await;
    let m = signup(&app, "carte_s").await;
    let key = send_card(&app, &m).await;
    trigger(&app, &m).await;
    assert!(!exists(&app, &key).await, "{label}");
    assert!(objects(&app).await.is_empty(), "{label}");
}

async fn request_deletion(app: &TestApp, m: &Member, mode: &str) -> StatusCode {
    app.bearer(
        Method::DELETE,
        "/me",
        &m.token,
        Some(json!({"password": PASSWORD, "observations": mode})),
    )
    .await
    .0
}

async fn grace_token(app: &TestApp, m: &Member) -> String {
    let (s, _, v) = app.login(&m.pseudonym, PASSWORD).await;
    assert_eq!(s, StatusCode::OK);
    v["access_token"].as_str().unwrap().to_string()
}

#[tokio::test]
async fn the_card_survives_the_grace_period_and_is_erased_with_the_account() {
    for mode in ["anonymise", "delete"] {
        let app = required_app().await;
        let m = signup(&app, "carte_t").await;
        let key = send_card(&app, &m).await;
        assert_eq!(request_deletion(&app, &m, mode).await, StatusCode::ACCEPTED);
        assert!(exists(&app, &key).await);
        let token = grace_token(&app, &m).await;
        let (s, _, v) = app.send(Method::GET, MINE, Some(&token), None).await;
        assert_eq!(
            (s, v["code"].as_str()),
            (StatusCode::FORBIDDEN, Some("account_deletion_pending"))
        );
        let (s, _, v) = upload(&app, &token, &card_jpeg(320, 200)).await;
        assert_eq!(
            (s, v["code"].as_str()),
            (StatusCode::FORBIDDEN, Some("account_deletion_pending"))
        );
        app.state.clock.advance(Duration::days(27));
        purge_at_clock(&app).await;
        assert!(exists(&app, &key).await, "{mode}");
        app.state.clock.advance(Duration::days(2));
        let report = purge_at_clock(&app).await;
        assert_eq!(report.due_deletions, 1);
        assert!(!exists(&app, &key).await, "{mode}");
        assert!(objects(&app).await.is_empty());
        assert_eq!(
            app.count(&format!("SELECT COUNT(*) FROM users WHERE id = '{}'", m.id))
                .await,
            0
        );
    }
}

#[tokio::test]
async fn immediate_and_admin_erasure_delete_the_card_object() {
    assert_erased_by("effacer immédiatement", async |app, m| {
        assert_eq!(
            request_deletion(app, m, "anonymise").await,
            StatusCode::ACCEPTED
        );
        let (s, _, _) = app
            .bearer(
                Method::POST,
                "/me/deletion/confirm",
                &grace_token(app, m).await,
                Some(json!({"password": PASSWORD})),
            )
            .await;
        assert_eq!(s, StatusCode::NO_CONTENT);
    })
    .await;
    for mode in ["anonymise", "delete"] {
        assert_erased_by(&format!("admin {mode}"), async |app, m| {
            assert_eq!(
                app.delete(&format!("/admin/users/{}?mode={mode}", m.id), ADMIN)
                    .await,
                StatusCode::NO_CONTENT
            );
        })
        .await;
    }
}

#[tokio::test]
async fn purges_delete_the_card_object_of_pending_rejected_and_inactive_accounts() {
    assert_erased_by("pending 31 days", async |app, m| {
        set(app, &m.id, "created_at = ?", &ago(31)).await;
        assert_eq!(purge_at_clock(app).await.pending_accounts, 1);
    })
    .await;
    assert_erased_by("rejected 31 days", async |app, m| {
        app.set_status(&m.id, "rejected").await;
        set(app, &m.id, "status_changed_at = ?", &ago(31)).await;
        assert_eq!(purge_at_clock(app).await.rejected_accounts, 1);
    })
    .await;
    assert_erased_by("inactive three years", async |app, m| {
        app.set_status(&m.id, "active").await;
        set(app, &m.id, "last_seen_at = ?", &ago(3 * 365 + 2)).await;
        assert_eq!(purge_at_clock(app).await.accounts, 1);
    })
    .await;

    let app = required_app().await;
    let m = signup(&app, "carte_u").await;
    let key = send_card(&app, &m).await;
    set(&app, &m.id, "created_at = ?", &ago(31)).await;
    set(&app, &m.id, "membership_card_requested_at = ?", &ago(2)).await;
    assert_eq!(purge_at_clock(&app).await.pending_accounts, 0);
    assert!(exists(&app, &key).await);
    set(&app, &m.id, "membership_card_requested_at = ?", &ago(31)).await;
    assert_eq!(purge_at_clock(&app).await.pending_accounts, 1);
    assert!(!exists(&app, &key).await);
}

#[tokio::test]
async fn the_daily_sweep_removes_only_old_unreferenced_objects() {
    let app = required_app().await;
    let m = signup(&app, "carte_v").await;
    let kept = send_card(&app, &m).await;
    let orphan = format!("{MEMBERSHIP_CARD_PREFIX}{}.jpg", "a".repeat(64));
    app.state
        .photos
        .put(&orphan, bytes::Bytes::from_static(b"orphan"))
        .await
        .unwrap();

    let report = purge_at_clock(&app).await;
    assert_eq!(report.orphan_membership_cards, 0);
    assert!(exists(&app, &orphan).await);

    let later = Utc::now() + Duration::hours(2);
    let report = retention::purge_at(&app.state.pool, app.state.photos.as_ref(), later)
        .await
        .unwrap();
    assert_eq!(report.orphan_membership_cards, 1);
    assert!(!exists(&app, &orphan).await);
    assert!(exists(&app, &kept).await);
}

#[derive(Clone, Default)]
struct Logs(Arc<Mutex<Vec<u8>>>);

impl Write for Logs {
    fn write(&mut self, buf: &[u8]) -> std::io::Result<usize> {
        self.0.lock().unwrap().extend_from_slice(buf);
        Ok(buf.len())
    }

    fn flush(&mut self) -> std::io::Result<()> {
        Ok(())
    }
}

fn capture_logs() -> Logs {
    static LOGS: std::sync::OnceLock<Logs> = std::sync::OnceLock::new();
    LOGS.get_or_init(|| {
        let logs = Logs::default();
        let sink = logs.clone();
        tracing::subscriber::set_global_default(
            tracing_subscriber::fmt()
                .with_max_level(tracing::Level::TRACE)
                .with_ansi(false)
                .with_writer(move || sink.clone())
                .finish(),
        )
        .expect("global subscriber");
        logs
    })
    .clone()
}

#[tokio::test]
async fn the_card_never_leaks_into_other_surfaces_or_logs() {
    let logs = capture_logs();
    let app = required_app().await;
    let m = signup(&app, "carte_w").await;
    let first = send_card(&app, &m).await;
    let (s, _, _) = upload(&app, &m.token, &card_jpeg(330, 210)).await;
    assert_eq!(s, StatusCode::OK);
    let key = card_key(&app, &m.id).await.unwrap();
    assert_eq!(approve(&app, &m.id).await.0, StatusCode::OK);
    let admin = app.token(ADMIN);
    let (s, _, _) = app
        .send_raw(
            Method::GET,
            &format!("/api/v1/admin/users/{}/membership-card", m.id),
            Some(&admin),
            None,
        )
        .await;
    assert_eq!(s, StatusCode::OK);
    let stored = app.state.photos.get(&key).await.unwrap().unwrap();
    assert!(contains(&stored, &[0xFF, 0xD8, 0xFF, 0xE0]));

    let alice = app.token(ALICE);
    let secrets = [key.as_str(), first.as_str()];
    let surfaces: Vec<(String, String)> = vec![
        ("/me".into(), m.token.clone()),
        ("/me/export".into(), m.token.clone()),
        ("/sync/pull".into(), m.token.clone()),
        ("/admin/users".into(), admin.clone()),
        (format!("/admin/users/{}", m.id), admin.clone()),
        ("/admin/events".into(), admin.clone()),
        ("/admin/audit".into(), admin.clone()),
        ("/admin/summary".into(), admin.clone()),
        ("/admin/storage".into(), admin.clone()),
        (format!("/users/{}", m.id), alice.clone()),
        ("/search?q=carte_w".into(), alice.clone()),
        ("/media".into(), alice.clone()),
        ("/me/security-events".into(), m.token.clone()),
        ("/exports/observations.csv".into(), admin.clone()),
        ("/exports/nests.csv".into(), admin.clone()),
    ];
    for (path, token) in surfaces {
        let (s, _, body) = app
            .send_raw(Method::GET, &format!("/api/v1{path}"), Some(&token), None)
            .await;
        assert_eq!(s, StatusCode::OK, "{path}");
        assert_clean(&path, &body, &secrets);
    }
    let (_, _, export) = app
        .send_raw(Method::GET, "/api/v1/me/export", Some(&m.token), None)
        .await;
    let export: Value = serde_json::from_slice(&export).unwrap();
    assert_eq!(export["membership_card_url"], "/api/v1/me/membership-card");
    let (_, _, member_csv) = app
        .send_raw(
            Method::GET,
            "/api/v1/exports/observations.csv",
            Some(&alice),
            None,
        )
        .await;
    assert_clean("member csv", &member_csv, &secrets);

    let out = tempfile::tempdir().unwrap();
    sauvbusard_server::snapshot::generate(&app.state.pool, &app.state.config, out.path())
        .await
        .unwrap();
    let mut files = 0;
    for entry in std::fs::read_dir(out.path()).unwrap() {
        let path = entry.unwrap().path();
        if path.is_file() {
            files += 1;
            assert_clean(
                &path.display().to_string(),
                &std::fs::read(&path).unwrap(),
                &secrets,
            );
        }
    }
    assert!(files > 0);

    assert_eq!(
        app.delete(&format!("/admin/users/{}?mode=delete", m.id), ADMIN)
            .await,
        StatusCode::NO_CONTENT
    );
    let text = String::from_utf8_lossy(&logs.0.lock().unwrap()).to_string();
    assert!(!text.is_empty());
    for secret in secrets {
        assert!(!text.contains(secret), "logs leak a storage key");
        assert!(!text.contains(secret.trim_start_matches(MEMBERSHIP_CARD_PREFIX)));
    }
    assert!(!text.contains("SECRET-GPS"));
}

#[tokio::test]
async fn uploads_beyond_the_global_storage_cap_are_refused_without_writing() {
    let app = TestApp::with_args(&[
        "--registration-requires-membership-card",
        "true",
        "--media-storage-max-bytes",
        "100",
    ])
    .await;
    let m = signup(&app, "carte_x").await;
    let (s, _, v) = upload(&app, &m.token, &card_jpeg(320, 200)).await;
    assert_eq!(
        (s, v["code"].as_str()),
        (StatusCode::INSUFFICIENT_STORAGE, Some("storage_full"))
    );
    assert!(objects(&app).await.is_empty());
    assert_eq!(card_state(&app, &m.id).await, "missing");
}

#[tokio::test]
async fn the_seed_loads_cards_with_their_verifier() {
    let app = TestApp::new().await;
    std::fs::write(app.dir.path().join("carte.jpg"), card_jpeg(320, 200)).unwrap();
    let doc = json!({"users": [
        {"id": uid(11), "pseudonym": "seed_carte", "password": PASSWORD, "role": "observer", "membership_card": {
            "state": "verified", "file": "carte.jpg", "verified_at": "2026-12-01T10:00:00Z", "verified_by": uid(12)}},
        {"id": uid(12), "pseudonym": "seed_admin", "password": PASSWORD, "role": "admin"},
        {"id": uid(13), "pseudonym": "seed_sans", "password": PASSWORD, "membership_card": {"state": "missing"}},
    ]});
    seed::run_in(&app.state, &doc, app.dir.path())
        .await
        .unwrap();
    let key = card_key(&app, &uid(11)).await.expect("key");
    assert!(key.starts_with(MEMBERSHIP_CARD_PREFIX));
    let stored = app.state.photos.get(&key).await.unwrap().unwrap();
    assert!(!contains(&stored, GPS));
    assert_eq!(card_state(&app, &uid(12)).await, "not_required");
    assert_eq!(card_state(&app, &uid(13)).await, "missing");
    assert_eq!(card_key(&app, &uid(13)).await, None);
    let verified_by: String = sqlx::query_scalar(
        "SELECT v.pseudonym FROM users u JOIN users v ON v.id = u.membership_card_verified_by WHERE u.id = ?",
    )
    .bind(uid(11))
    .fetch_one(&app.state.pool)
    .await
    .unwrap();
    assert_eq!(verified_by, "seed_admin");
}

#[tokio::test]
async fn cards_of_unapproved_accounts_cannot_fill_the_members_storage() {
    let cap: u64 = 50_000_000;
    let app = TestApp::with_args(&[
        "--registration-requires-membership-card",
        "true",
        "--media-storage-max-bytes",
        &cap.to_string(),
    ])
    .await;
    app.seed().await;
    let first = signup(&app, "carte_a").await;
    send_card(&app, &first).await;
    sqlx::query("UPDATE users SET membership_card_bytes = ? WHERE id = ?")
        .bind(cap as i64)
        .bind(&first.id)
        .execute(&app.state.pool)
        .await
        .unwrap();

    let second = signup(&app, "carte_b").await;
    let (s, _, v) = upload(&app, &second.token, &card_jpeg(320, 200)).await;
    assert_eq!(
        (s, v["code"].as_str()),
        (StatusCode::INSUFFICIENT_STORAGE, Some("storage_full"))
    );

    let (ct, body) = multipart(
        &[("id", &uid(9100)), ("observation_id", OBS_PLAIN)],
        &[
            ("file", common::media::PHOTO),
            ("thumb", common::media::THUMB),
        ],
    );
    let r = app
        .call(
            Method::POST,
            "/api/v1/photos",
            Some(ALICE),
            &[("content-type", ct)],
            body,
        )
        .await;
    assert_eq!(r.status, StatusCode::CREATED, "{}", r.json());
}
