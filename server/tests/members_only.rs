mod common;

use axum::http::{HeaderMap, Method, StatusCode, header};
use chrono::Duration;
use common::*;
use serde_json::{Value, json};
use std::collections::BTreeSet;

const SITE: &str = "https://site.example.test";

async fn app() -> TestApp {
    let dir = tempfile::tempdir().expect("dir");
    let snap = dir.keep().join("snap");
    let app = TestApp::with_args(&[
        "--snapshot-salt",
        "test-salt-test-salt",
        "--snapshot-dir",
        snap.to_str().expect("utf8"),
        "--cors-origins",
        SITE,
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

async fn snap(
    app: &TestApp,
    method: Method,
    file: &str,
    token: Option<&str>,
    extra: &[(&str, &str)],
) -> (StatusCode, HeaderMap, Value) {
    let auth = token.map(|t| format!("Bearer {t}"));
    let mut headers: Vec<(&str, &str)> = extra.to_vec();
    if let Some(a) = &auth {
        headers.push(("authorization", a));
    }
    app.send_h(method, &format!("/snapshot/{file}"), &headers, None)
        .await
}

async fn create_token(app: &TestApp, token: &str, body: Value) -> (StatusCode, Value) {
    let (s, _, v) = app
        .bearer(Method::POST, "/me/tokens", token, Some(body))
        .await;
    (s, v)
}

async fn new_pat(app: &TestApp, token: &str, name: &str) -> (String, String) {
    let (s, v) = create_token(app, token, json!({"name": name, "password": PASSWORD})).await;
    assert_eq!(s, StatusCode::CREATED, "{v}");
    (
        v["id"].as_str().expect("id").to_string(),
        v["token"].as_str().expect("token").to_string(),
    )
}

async fn manifest_status(app: &TestApp, token: &str) -> StatusCode {
    snap(app, Method::GET, "manifest.json", Some(token), &[])
        .await
        .0
}

#[tokio::test]
async fn snapshot_answers_only_active_approved_accounts() {
    let app = app().await;
    for token in [None, Some("garbage"), Some("sbp_unknown-token")] {
        for method in [Method::GET, Method::HEAD] {
            let (s, h, v) = snap(&app, method.clone(), "observations.csv", token, &[]).await;
            assert_eq!(s, StatusCode::UNAUTHORIZED, "{token:?} {method}");
            if method == Method::GET {
                assert_eq!(v["code"], "unauthorized");
                assert_eq!(h[header::CONTENT_TYPE], "application/problem+json");
            }
        }
    }

    let (_, pending) = app.register("en_attente").await;
    let pending = pending["access_token"].as_str().expect("token");
    let (s, _, v) = snap(&app, Method::GET, "manifest.json", Some(pending), &[]).await;
    assert_eq!(
        (s, v["code"].as_str()),
        (StatusCode::FORBIDDEN, Some("account_pending"))
    );

    let (id, token) = active_manager(&app, "membre_ok").await;
    let (s, h, _) = snap(&app, Method::GET, "nests.csv", Some(&token), &[]).await;
    assert_eq!(s, StatusCode::OK);
    assert_eq!(
        h[header::CACHE_CONTROL],
        "private, max-age=300, must-revalidate"
    );
    let vary: Vec<String> = h
        .get_all(header::VARY)
        .iter()
        .map(|v| v.to_str().expect("vary").to_lowercase())
        .collect();
    assert!(vary.iter().any(|v| v.contains("authorization")), "{vary:?}");
    assert!(vary.iter().any(|v| v.contains("origin")), "{vary:?}");
    assert!(!h.contains_key(header::ACCESS_CONTROL_ALLOW_ORIGIN));
    let (s, _, _) = snap(&app, Method::HEAD, "nests.csv", Some(&token), &[]).await;
    assert_eq!(s, StatusCode::OK);

    sqlx::query("UPDATE users SET deletion_requested_at = '2026-01-01T00:00:00.000Z', deletion_due_at = '2099-01-01T00:00:00.000Z', deletion_mode = 'anonymise' WHERE id = ?")
        .bind(&id)
        .execute(&app.state.pool)
        .await
        .expect("deletion");
    let (s, _, v) = snap(&app, Method::GET, "nests.csv", Some(&token), &[]).await;
    assert_eq!(
        (s, v["code"].as_str()),
        (StatusCode::FORBIDDEN, Some("account_deletion_pending"))
    );

    let (id, token) = active_manager(&app, "membre_suspendu").await;
    app.set_status(&id, "suspended").await;
    let (s, _, v) = snap(&app, Method::GET, "nests.csv", Some(&token), &[]).await;
    assert_eq!(
        (s, v["code"].as_str()),
        (StatusCode::FORBIDDEN, Some("account_suspended"))
    );
    let (id, token) = active_manager(&app, "membre_refuse").await;
    app.set_status(&id, "rejected").await;
    let (s, _, v) = snap(&app, Method::GET, "nests.csv", Some(&token), &[]).await;
    assert_eq!(
        (s, v["code"].as_str()),
        (StatusCode::FORBIDDEN, Some("account_rejected"))
    );
}

#[tokio::test]
async fn personal_token_keeps_etag_range_and_conditional_requests() {
    let app = app().await;
    let (_, session) = active_manager(&app, "membre_range").await;
    let (_, pat) = new_pat(&app, &session, "duckdb").await;
    let (s, h, _) = snap(&app, Method::GET, "codes.csv", Some(&pat), &[]).await;
    assert_eq!(s, StatusCode::OK);
    let etag = h[header::ETAG].to_str().expect("etag").to_string();
    let len: usize = h[header::CONTENT_LENGTH]
        .to_str()
        .expect("len")
        .parse()
        .expect("len");
    let (s, h, _) = snap(
        &app,
        Method::GET,
        "codes.csv",
        Some(&pat),
        &[("range", "bytes=0-9")],
    )
    .await;
    assert_eq!(s, StatusCode::PARTIAL_CONTENT);
    assert_eq!(h[header::CONTENT_RANGE], format!("bytes 0-9/{len}"));
    let (s, h, _) = snap(
        &app,
        Method::GET,
        "codes.csv",
        Some(&pat),
        &[("range", "bytes=0-9"), ("if-range", &etag)],
    )
    .await;
    assert_eq!(s, StatusCode::PARTIAL_CONTENT);
    assert_eq!(
        h[header::CACHE_CONTROL],
        "private, max-age=300, must-revalidate"
    );
    let (s, h, _) = snap(
        &app,
        Method::GET,
        "codes.csv",
        Some(&pat),
        &[("if-none-match", &etag)],
    )
    .await;
    assert_eq!(s, StatusCode::NOT_MODIFIED);
    assert_eq!(h[header::ETAG].to_str().expect("etag"), etag);
    let (s, ..) = snap(
        &app,
        Method::GET,
        "codes.csv",
        None,
        &[("if-none-match", &etag)],
    )
    .await;
    assert_eq!(s, StatusCode::UNAUTHORIZED);
}

#[tokio::test]
async fn cors_admits_the_site_origin_only() {
    let app = app().await;
    let preflight = |origin: &'static str| {
        let app = &app;
        async move {
            app.send_h(
                Method::OPTIONS,
                "/snapshot/observations.csv",
                &[
                    ("origin", origin),
                    ("access-control-request-method", "GET"),
                    (
                        "access-control-request-headers",
                        "authorization,range,if-range,if-none-match",
                    ),
                ],
                None,
            )
            .await
        }
    };
    let (s, h, _) = preflight(SITE).await;
    assert!(s.is_success());
    assert_eq!(h["access-control-allow-origin"], SITE);
    let allowed = h["access-control-allow-headers"]
        .to_str()
        .expect("headers")
        .to_lowercase();
    for name in ["authorization", "range", "if-range", "if-none-match"] {
        assert!(allowed.contains(name), "{name} in {allowed}");
    }
    let (_, h, _) = preflight("https://evil.example.test").await;
    assert!(!h.contains_key("access-control-allow-origin"));

    let (_, token) = active_manager(&app, "membre_cors").await;
    let (s, h, _) = snap(
        &app,
        Method::GET,
        "manifest.json",
        Some(&token),
        &[("origin", SITE)],
    )
    .await;
    assert_eq!(s, StatusCode::OK);
    assert_eq!(h["access-control-allow-origin"], SITE);
    let exposed = h["access-control-expose-headers"]
        .to_str()
        .expect("expose")
        .to_lowercase();
    for name in ["etag", "content-range", "accept-ranges", "content-length"] {
        assert!(exposed.contains(name), "{name} in {exposed}");
    }
    let (_, h, _) = snap(
        &app,
        Method::GET,
        "manifest.json",
        Some(&token),
        &[("origin", "https://evil.example.test")],
    )
    .await;
    assert!(!h.contains_key("access-control-allow-origin"));
}

#[tokio::test]
async fn snapshot_downloads_are_rate_limited_per_account_and_logged() {
    let app = app().await;
    let (id, token) = active_manager(&app, "membre_journal").await;
    assert_eq!(manifest_status(&app, &token).await, StatusCode::OK);
    let (s, ..) = snap(
        &app,
        Method::GET,
        "codes.csv",
        Some(&token),
        &[("range", "bytes=0-3")],
    )
    .await;
    assert_eq!(s, StatusCode::PARTIAL_CONTENT);
    let logged: Vec<(String, String, String)> = sqlx::query_as(
        "SELECT actor_pseudonym, entity_type, entity_id FROM access_audit WHERE actor_id = ? ORDER BY entity_id",
    )
    .bind(&id)
    .fetch_all(&app.state.pool)
    .await
    .expect("audit");
    assert_eq!(
        logged,
        vec![
            (
                "membre_journal".into(),
                "export".into(),
                "snapshot/codes.csv".into()
            ),
            (
                "membre_journal".into(),
                "export".into(),
                "snapshot/manifest.json".into()
            ),
        ]
    );
    let dump = format!("{:?}", logged);
    assert!(!dump.contains(&token));

    let mut limited = None;
    for _ in 0..400 {
        let s = manifest_status(&app, &token).await;
        if s == StatusCode::TOO_MANY_REQUESTS {
            limited = Some(s);
            break;
        }
    }
    assert_eq!(limited, Some(StatusCode::TOO_MANY_REQUESTS));
    let (_, other) = active_manager(&app, "membre_voisin").await;
    assert_eq!(manifest_status(&app, &other).await, StatusCode::OK);
}

#[tokio::test]
async fn token_creation_requires_reauthentication_and_an_active_account() {
    let app = app().await;
    let (_, pending) = app.register("pat_attente").await;
    let pending = pending["access_token"].as_str().expect("token").to_string();
    let (s, v) = create_token(&app, &pending, json!({"name": "x", "password": PASSWORD})).await;
    assert_eq!(
        (s, v["code"].as_str()),
        (StatusCode::FORBIDDEN, Some("account_pending"))
    );

    let (_, token) = active_manager(&app, "pat_reauth").await;
    let (s, _) = create_token(&app, &token, json!({"name": "mcp"})).await;
    assert_eq!(s, StatusCode::UNPROCESSABLE_ENTITY);
    let (s, v) = create_token(
        &app,
        &token,
        json!({"name": "mcp", "password": "wrong-password-1"}),
    )
    .await;
    assert_eq!(
        (s, v["code"].as_str()),
        (StatusCode::UNAUTHORIZED, Some("invalid_credentials"))
    );
    for body in [
        json!({"name": "", "password": PASSWORD}),
        json!({"name": "   ", "password": PASSWORD}),
        json!({"name": "x".repeat(61), "password": PASSWORD}),
        json!({"name": "a\nb", "password": PASSWORD}),
        json!({"name": "mcp", "expires_in_days": 0, "password": PASSWORD}),
        json!({"name": "mcp", "expires_in_days": 366, "password": PASSWORD}),
    ] {
        let (s, v) = create_token(&app, &token, body.clone()).await;
        assert_eq!(
            (s, v["code"].as_str()),
            (StatusCode::UNPROCESSABLE_ENTITY, Some("validation")),
            "{body}"
        );
    }
    assert_eq!(app.count("SELECT COUNT(*) FROM personal_tokens").await, 0);

    let (s, v) = create_token(
        &app,
        &token,
        json!({"name": "é".repeat(60), "password": PASSWORD}),
    )
    .await;
    assert_eq!(s, StatusCode::CREATED);
    let created =
        sauvbusard_server::domain::time::parse(v["created_at"].as_str().expect("c")).expect("c");
    let expires =
        sauvbusard_server::domain::time::parse(v["expires_at"].as_str().expect("e")).expect("e");
    assert_eq!(expires - created, Duration::days(90));
    let secret = v["token"].as_str().expect("token");
    let body = secret.strip_prefix("sbp_").expect("prefix");
    assert_eq!(body.len(), 43);
    assert!(
        body.chars()
            .all(|c| c.is_ascii_alphanumeric() || c == '-' || c == '_')
    );

    let (s, v) = create_token(
        &app,
        &token,
        json!({"name": "court", "expires_in_days": 365, "password": PASSWORD}),
    )
    .await;
    assert_eq!(s, StatusCode::CREATED);
    let created =
        sauvbusard_server::domain::time::parse(v["created_at"].as_str().expect("c")).expect("c");
    let expires =
        sauvbusard_server::domain::time::parse(v["expires_at"].as_str().expect("e")).expect("e");
    assert_eq!(expires - created, Duration::days(365));
}

#[tokio::test]
async fn token_creation_asks_for_the_second_factor_when_enabled() {
    let app = app().await;
    let (s, _, v) = app
        .bearer(
            Method::POST,
            "/me/2fa/setup",
            &app.token(ALICE),
            Some(json!({"password": PASSWORD})),
        )
        .await;
    assert_eq!(s, StatusCode::OK);
    let secret = sauvbusard_server::auth::crypto::base32_decode(v["secret"].as_str().expect("s"))
        .expect("b32");
    let (s, _, _) = app
        .bearer(
            Method::POST,
            "/me/2fa/enable",
            &app.token(ALICE),
            Some(json!({"code": app.totp(&secret, 0)})),
        )
        .await;
    assert_eq!(s, StatusCode::OK);
    sqlx::query("UPDATE users SET role = 'data_manager' WHERE id = ?")
        .bind(ALICE)
        .execute(&app.state.pool)
        .await
        .expect("grade");
    let (_, _, login) = app.login("alice_test", PASSWORD).await;
    let (_, _, pair) = app
        .anon(
            Method::POST,
            "/auth/login/mfa",
            Some(json!({"mfa_token": login["mfa_token"], "code": app.totp(&secret, 1)})),
        )
        .await;
    let session = pair["access_token"].as_str().expect("session").to_string();
    let (s, v) = create_token(&app, &session, json!({"name": "mcp", "password": PASSWORD})).await;
    assert_eq!(
        (s, v["code"].as_str()),
        (StatusCode::UNAUTHORIZED, Some("mfa_invalid"))
    );
    app.state.clock.advance(Duration::seconds(60));
    let (s, _) = create_token(
        &app,
        &session,
        json!({"name": "mcp", "password": PASSWORD, "code": app.totp(&secret, 0)}),
    )
    .await;
    assert_eq!(s, StatusCode::CREATED);
}

#[tokio::test]
async fn token_lifecycle_list_use_revoke_and_audit() {
    let app = app().await;
    let (uid, session) = active_manager(&app, "pat_cycle").await;
    let (id, pat) = new_pat(&app, &session, "Claude Code").await;

    let (s, _, list) = app.bearer(Method::GET, "/me/tokens", &session, None).await;
    assert_eq!(s, StatusCode::OK);
    assert_eq!(list.as_array().expect("list").len(), 1);
    assert_eq!(list[0]["id"], id.as_str());
    assert_eq!(list[0]["name"], "Claude Code");
    assert_eq!(list[0]["last_used_at"], Value::Null);
    let text = list.to_string();
    assert!(!text.contains(&pat) && !text.contains("token_hash") && !text.contains("\"token\""));

    let stored: String = sqlx::query_scalar("SELECT token_hash FROM personal_tokens WHERE id = ?")
        .bind(&id)
        .fetch_one(&app.state.pool)
        .await
        .expect("hash");
    assert_eq!(stored, sauvbusard_server::auth::pat::hash(&pat));
    assert_ne!(stored, pat);

    assert_eq!(manifest_status(&app, &pat).await, StatusCode::OK);
    let last_used = || async {
        sqlx::query_scalar::<_, Option<String>>(
            "SELECT last_used_at FROM personal_tokens WHERE id = ?",
        )
        .bind(&id)
        .fetch_one(&app.state.pool)
        .await
        .expect("last used")
    };
    let first = last_used().await.expect("set on first use");
    app.state.clock.advance(Duration::minutes(30));
    assert_eq!(manifest_status(&app, &pat).await, StatusCode::OK);
    assert_eq!(last_used().await.as_deref(), Some(first.as_str()));
    app.state.clock.advance(Duration::minutes(31));
    assert_eq!(manifest_status(&app, &pat).await, StatusCode::OK);
    let second = last_used().await.expect("updated");
    assert!(second > first);

    let (_, other) = active_manager(&app, "pat_autre").await;
    let (s, _, _) = app
        .bearer(Method::DELETE, &format!("/me/tokens/{id}"), &other, None)
        .await;
    assert_eq!(s, StatusCode::NOT_FOUND);
    assert_eq!(manifest_status(&app, &pat).await, StatusCode::OK);

    let (s, _, _) = app
        .bearer(Method::DELETE, &format!("/me/tokens/{id}"), &session, None)
        .await;
    assert_eq!(s, StatusCode::NO_CONTENT);
    let (s, _, v) = snap(&app, Method::GET, "manifest.json", Some(&pat), &[]).await;
    assert_eq!(
        (s, v["code"].as_str()),
        (StatusCode::UNAUTHORIZED, Some("unauthorized"))
    );
    let (s, _, _) = app
        .bearer(Method::DELETE, &format!("/me/tokens/{id}"), &session, None)
        .await;
    assert_eq!(s, StatusCode::NOT_FOUND);
    let (_, _, list) = app.bearer(Method::GET, "/me/tokens", &session, None).await;
    assert_eq!(list, json!([]));

    let events: Vec<(String, Option<String>, Option<String>)> = sqlx::query_as(
        "SELECT kind, target_type, target_id FROM account_events WHERE user_id = ? AND kind LIKE 'token_%' ORDER BY at, rowid",
    )
    .bind(&uid)
    .fetch_all(&app.state.pool)
    .await
    .expect("events");
    assert_eq!(
        events,
        vec![
            (
                "token_created".into(),
                Some("personal_token".into()),
                Some(id.clone())
            ),
            (
                "token_revoked".into(),
                Some("personal_token".into()),
                Some(id.clone())
            ),
        ]
    );
    let (_, _, history) = app
        .bearer(Method::GET, "/me/security-events", &session, None)
        .await;
    let kinds: Vec<&str> = history
        .as_array()
        .expect("events")
        .iter()
        .filter_map(|e| e["kind"].as_str())
        .collect();
    assert!(kinds.contains(&"token_created") && kinds.contains(&"token_revoked"));

    let secret_body = pat.strip_prefix("sbp_").expect("prefix");
    for table in ["account_events", "admin_events", "access_audit"] {
        let rows: Vec<String> = sqlx::query_scalar(sqlx::AssertSqlSafe(format!(
            "SELECT json_array(*) FROM (SELECT * FROM {table})"
        )))
        .fetch_all(&app.state.pool)
        .await
        .unwrap_or_default();
        assert!(rows.iter().all(|r| !r.contains(secret_body)), "{table}");
    }
}

#[tokio::test]
async fn at_most_five_active_tokens_per_account() {
    let app = app().await;
    let (_, session) = active_manager(&app, "pat_cinq").await;
    let mut ids = Vec::new();
    for n in 0..5 {
        ids.push(new_pat(&app, &session, &format!("jeton {n}")).await.0);
    }
    let (s, v) = create_token(
        &app,
        &session,
        json!({"name": "sixième", "password": PASSWORD}),
    )
    .await;
    assert_eq!(
        (s, v["code"].as_str()),
        (StatusCode::CONFLICT, Some("token_limit_reached"))
    );
    let (s, _, _) = app
        .bearer(
            Method::DELETE,
            &format!("/me/tokens/{}", ids[0]),
            &session,
            None,
        )
        .await;
    assert_eq!(s, StatusCode::NO_CONTENT);
    new_pat(&app, &session, "remplaçant").await;
}

#[tokio::test]
async fn expired_tokens_stop_working_and_leave_the_list() {
    let app = app().await;
    let (_, session) = active_manager(&app, "pat_expire").await;
    let (s, v) = create_token(
        &app,
        &session,
        json!({"name": "court", "expires_in_days": 1, "password": PASSWORD}),
    )
    .await;
    assert_eq!(s, StatusCode::CREATED);
    let pat = v["token"].as_str().expect("token").to_string();
    assert_eq!(manifest_status(&app, &pat).await, StatusCode::OK);
    app.state.clock.advance(Duration::hours(23));
    assert_eq!(manifest_status(&app, &pat).await, StatusCode::OK);
    app.state.clock.advance(Duration::hours(2));
    let (s, _, v) = snap(&app, Method::GET, "manifest.json", Some(&pat), &[]).await;
    assert_eq!(
        (s, v["code"].as_str()),
        (StatusCode::UNAUTHORIZED, Some("unauthorized"))
    );
    let session = app.token(
        &sqlx::query_scalar::<_, String>("SELECT id FROM users WHERE pseudonym = 'pat_expire'")
            .fetch_one(&app.state.pool)
            .await
            .expect("id"),
    );
    let (_, _, list) = app.bearer(Method::GET, "/me/tokens", &session, None).await;
    assert_eq!(list, json!([]));
    for _ in 0..5 {
        new_pat(&app, &session, "neuf").await;
    }
}

#[tokio::test]
async fn tokens_die_with_password_change_reset_suspension_deletion_and_erasure() {
    let app = app().await;

    let (_, session) = active_manager(&app, "pat_mdp").await;
    let (_, pat) = new_pat(&app, &session, "a").await;
    let (s, _, _) = app
        .bearer(
            Method::POST,
            "/me/password",
            &session,
            Some(json!({"current_password": PASSWORD, "new_password": "another-password-2"})),
        )
        .await;
    assert_eq!(s, StatusCode::OK);
    assert_eq!(manifest_status(&app, &pat).await, StatusCode::UNAUTHORIZED);

    let (uid, session) = active_manager(&app, "pat_reset").await;
    let (_, pat) = new_pat(&app, &session, "b").await;
    let (s, v) = app
        .post(&format!("/admin/users/{uid}/reset-code"), ADMIN, json!({}))
        .await;
    assert_eq!(s, StatusCode::CREATED, "{v}");
    let (s, _, _) = app
        .anon(
            Method::POST,
            "/auth/recover",
            Some(json!({"login": "pat_reset", "code": v["code"], "new_password": "another-password-3"})),
        )
        .await;
    assert_eq!(s, StatusCode::OK);
    assert_eq!(manifest_status(&app, &pat).await, StatusCode::UNAUTHORIZED);

    let (uid, session) = active_manager(&app, "pat_suspendu").await;
    let (_, pat) = new_pat(&app, &session, "c").await;
    let (s, v) = app
        .put(
            &format!("/admin/users/{uid}/status"),
            ADMIN,
            json!({"status": "suspended", "reason": "test"}),
        )
        .await;
    assert_eq!(s, StatusCode::OK, "{v}");
    let (s, v) = app
        .put(
            &format!("/admin/users/{uid}/status"),
            ADMIN,
            json!({"status": "active"}),
        )
        .await;
    assert_eq!(s, StatusCode::OK, "{v}");
    assert_eq!(manifest_status(&app, &pat).await, StatusCode::UNAUTHORIZED);

    let (_, session) = active_manager(&app, "pat_depart").await;
    let (_, pat) = new_pat(&app, &session, "d").await;
    let (s, _, _) = app
        .bearer(
            Method::DELETE,
            "/me",
            &session,
            Some(json!({"password": PASSWORD, "observations": "anonymise"})),
        )
        .await;
    assert_eq!(s, StatusCode::ACCEPTED);
    assert_eq!(manifest_status(&app, &pat).await, StatusCode::UNAUTHORIZED);

    let (uid, session) = active_manager(&app, "pat_efface").await;
    let (_, pat) = new_pat(&app, &session, "e").await;
    let (s, _, _) = app
        .bearer(
            Method::DELETE,
            "/me",
            &session,
            Some(json!({"password": PASSWORD, "observations": "anonymise", "immediate": true})),
        )
        .await;
    assert_eq!(s, StatusCode::NO_CONTENT);
    assert_eq!(manifest_status(&app, &pat).await, StatusCode::UNAUTHORIZED);
    assert_eq!(
        app.count(&format!(
            "SELECT COUNT(*) FROM personal_tokens WHERE account_id = '{uid}'"
        ))
        .await,
        0
    );
    assert_eq!(
        app.count("SELECT COUNT(*) FROM personal_tokens WHERE revoked_at IS NULL")
            .await,
        0
    );
}

type EventRow = (
    String,
    String,
    Option<String>,
    Option<String>,
    Option<String>,
);

struct Route {
    path: String,
    api: bool,
}

fn discover_routes() -> Vec<Route> {
    let root = std::path::Path::new(env!("CARGO_MANIFEST_DIR")).join("src");
    let mut stack = vec![root];
    let mut found = Vec::new();
    while let Some(dir) = stack.pop() {
        for entry in std::fs::read_dir(&dir).expect("src") {
            let path = entry.expect("entry").path();
            if path.is_dir() {
                stack.push(path);
                continue;
            }
            if path.extension().is_none_or(|e| e != "rs") {
                continue;
            }
            let text = std::fs::read_to_string(&path).expect("read");
            let api = !path.ends_with("snapshot/mod.rs");
            let mut rest = text.as_str();
            while let Some(i) = rest.find(".route(") {
                rest = &rest[i + ".route(".len()..];
                let trimmed = rest.trim_start();
                if let Some(lit) = trimmed.strip_prefix('"') {
                    let end = lit.find('"').expect("closing quote");
                    found.push(Route {
                        path: lit[..end].to_string(),
                        api,
                    });
                }
            }
        }
    }
    found
}

fn concrete(path: &str) -> String {
    path.split('/')
        .map(|seg| match seg {
            "{*path}" => "manifest.json".to_string(),
            "{type}" => "observation".to_string(),
            s if s.starts_with('{') => uid(999_999),
            s => s.to_string(),
        })
        .collect::<Vec<_>>()
        .join("/")
}

const PUBLIC: [&str; 8] = [
    "/health",
    "/reference",
    "/auth/register",
    "/auth/login",
    "/auth/login/mfa",
    "/auth/recover",
    "/auth/refresh",
    "/auth/logout",
];

fn openapi_paths() -> BTreeSet<String> {
    let spec = include_str!("../../docs/api/openapi.yaml");
    let body = spec.split("\npaths:\n").nth(1).expect("paths");
    let body = body.split("\ncomponents:").next().expect("components");
    body.lines()
        .filter(|l| l.starts_with("  /") && l.ends_with(':'))
        .map(|l| l.trim().trim_end_matches(':').to_string())
        .collect()
}

#[tokio::test]
async fn route_discovery_covers_the_whole_contract() {
    let routes = discover_routes();
    let api: BTreeSet<String> = routes
        .iter()
        .filter(|r| r.api)
        .map(|r| r.path.clone())
        .collect();
    assert!(
        routes
            .iter()
            .any(|r| !r.api && r.path == "/snapshot/{*path}")
    );
    for p in openapi_paths() {
        if p.starts_with("/snapshot/") {
            continue;
        }
        assert!(
            api.contains(&p),
            "{p} is in the contract but was not discovered"
        );
    }
    for p in &api {
        assert!(
            openapi_paths().contains(p),
            "{p} is routed but not in the contract"
        );
    }
}

const METHODS: [Method; 6] = [
    Method::GET,
    Method::HEAD,
    Method::POST,
    Method::PUT,
    Method::PATCH,
    Method::DELETE,
];

#[tokio::test]
async fn no_route_answers_data_without_an_active_account() {
    let app = app().await;
    let (_, pending) = app.register("route_attente").await;
    let pending = pending["access_token"].as_str().expect("token").to_string();
    let mut checked = 0;
    for route in discover_routes() {
        if PUBLIC.contains(&route.path.as_str()) {
            continue;
        }
        let path = concrete(&route.path);
        let url = if route.api {
            format!("/api/v1{path}")
        } else {
            path.clone()
        };
        for method in METHODS {
            let (s, _, _) = app.send(method.clone(), &url, None, Some(json!({}))).await;
            assert!(
                s == StatusCode::UNAUTHORIZED || s == StatusCode::METHOD_NOT_ALLOWED,
                "anonymous {method} {url} answered {s}"
            );
            if s == StatusCode::UNAUTHORIZED {
                checked += 1;
            }
            let (s, _, _) = app
                .send(method.clone(), &url, Some(&pending), Some(json!({})))
                .await;
            let me_route = route.path == "/me" || route.path.starts_with("/me/");
            assert!(
                !s.is_success() || me_route,
                "pending account {method} {url} answered {s}"
            );
        }
    }
    assert!(checked > 80, "only {checked} route methods checked");
}

const TOKEN_READS: [&str; 6] = [
    "GET /observations",
    "GET /observations/{id}",
    "GET /nests",
    "GET /nests/{id}",
    "GET /nests/{id}/visits",
    "GET /nests/{id}/chicks",
];

const TOKEN_WRITES: [&str; 14] = [
    "POST /observations",
    "PUT /observations/{id}",
    "DELETE /observations/{id}",
    "POST /nests",
    "PUT /nests/{id}",
    "DELETE /nests/{id}",
    "POST /nests/{id}/status",
    "POST /nests/{id}/visits",
    "PUT /nest-visits/{id}",
    "DELETE /nest-visits/{id}",
    "POST /nests/{id}/chicks",
    "PUT /nest-chicks/{id}",
    "DELETE /nest-chicks/{id}",
    "POST /trash/{type}/{id}/restore",
];

async fn walk_with_personal_token(app: &TestApp, pat: &str, write: bool) -> usize {
    let mut checked = 0;
    for route in discover_routes() {
        let path = concrete(&route.path);
        let url = if route.api {
            format!("/api/v1{path}")
        } else {
            path.clone()
        };
        for method in METHODS {
            let (s, _, v) = app
                .send(method.clone(), &url, Some(pat), Some(json!({})))
                .await;
            if !route.api && (method == Method::GET || method == Method::HEAD) {
                assert_eq!(s, StatusCode::OK, "{method} {url}");
                continue;
            }
            if PUBLIC.contains(&route.path.as_str()) || s == StatusCode::METHOD_NOT_ALLOWED {
                continue;
            }
            let key = format!("{method} {}", route.path);
            let head_of_read = method == Method::HEAD
                && TOKEN_READS.contains(&format!("GET {}", route.path).as_str());
            let code = if method == Method::HEAD {
                match s {
                    StatusCode::FORBIDDEN if TOKEN_WRITES.contains(&key.as_str()) => {
                        "token_scope_insufficient"
                    }
                    StatusCode::FORBIDDEN => "personal_token_not_allowed",
                    _ => "",
                }
            } else {
                v["code"].as_str().unwrap_or_default()
            };
            if TOKEN_READS.contains(&key.as_str()) || head_of_read {
                assert!(
                    s != StatusCode::UNAUTHORIZED && s != StatusCode::FORBIDDEN,
                    "personal token {key} answered {s} {v}"
                );
            } else if TOKEN_WRITES.contains(&key.as_str()) {
                if write {
                    assert!(
                        code != "token_scope_insufficient" && code != "personal_token_not_allowed",
                        "write token {key} answered {s} {v}"
                    );
                } else {
                    assert_eq!(
                        (s, code),
                        (StatusCode::FORBIDDEN, "token_scope_insufficient"),
                        "read token {key}"
                    );
                }
            } else if route.api {
                assert_eq!(
                    (s, code),
                    (StatusCode::FORBIDDEN, "personal_token_not_allowed"),
                    "personal token {key}"
                );
                checked += 1;
            } else {
                assert_eq!(s, StatusCode::METHOD_NOT_ALLOWED, "{key}");
            }
        }
    }
    checked
}

#[tokio::test]
async fn personal_tokens_open_only_their_scoped_routes() {
    let app = app().await;
    let (_, session) = active_manager(&app, "route_jeton").await;
    let (_, pat) = new_pat(&app, &session, "portée").await;
    let checked = walk_with_personal_token(&app, &pat, false).await;
    assert!(checked > 70, "only {checked} route methods checked");
    assert_eq!(manifest_status(&app, &pat).await, StatusCode::OK);

    let (s, v) = create_token(
        &app,
        &session,
        json!({"name": "écriture", "password": PASSWORD, "scopes": ["read", "write"]}),
    )
    .await;
    assert_eq!(s, StatusCode::CREATED, "{v}");
    let writer = v["token"].as_str().expect("token").to_string();
    let checked = walk_with_personal_token(&app, &writer, true).await;
    assert!(checked > 70, "only {checked} route methods checked");
}

#[tokio::test]
async fn data_surfaces_answer_an_active_member() {
    let app = app().await;
    let (id, token) = active_manager(&app, "membre_donnees").await;
    sqlx::query("UPDATE users SET role = 'data_manager' WHERE id = ?")
        .bind(&id)
        .execute(&app.state.pool)
        .await
        .expect("grade");
    for path in [
        "/stats/summary",
        "/stats/years",
        "/stats/effort",
        "/stats/areas?level=region",
        "/stats/phenology",
        "/stats/habitats",
        "/stats/protections",
        "/exports/observations.csv",
        "/exports/observations.geojson",
        "/exports/nests.csv",
        "/sectors",
    ] {
        let (s, _, _) = app.bearer(Method::GET, path, &token, None).await;
        assert_eq!(s, StatusCode::OK, "{path}");
        let (s, _, v) = app.anon(Method::GET, path, None).await;
        assert_eq!(
            (s, v["code"].as_str()),
            (StatusCode::UNAUTHORIZED, Some("unauthorized")),
            "{path}"
        );
    }
}

#[tokio::test]
async fn migration_0014_keeps_accounts_and_their_history() {
    let dir = tempfile::tempdir().expect("tempdir");
    let pool = sauvbusard_server::db::connect(&format!("sqlite://{}/old.db", dir.path().display()))
        .await
        .expect("db");
    sqlx::migrate!("./migrations")
        .run_to(13, &pool)
        .await
        .expect("migrate to 0013");
    sqlx::query("INSERT INTO users (id, pseudonym, password_hash, role, status, created_at, updated_at, last_seen_at) VALUES ('u-old', 'ancien_membre', 'x', 'observer', 'active', '2026-01-01T00:00:00.000Z', '2026-01-01T00:00:00.000Z', '2026-01-01T00:00:00.000Z')")
        .execute(&pool)
        .await
        .expect("user");
    sqlx::query("INSERT INTO account_events (id, user_id, kind, at, membership_card_reason) VALUES ('e1', 'u-old', 'membership_card_requested', '2026-02-01T00:00:00.000Z', 'expired'), ('e2', 'u-old', 'content_moderated', '2026-02-02T00:00:00.000Z', NULL)")
        .execute(&pool)
        .await
        .expect("events");
    sqlx::query("UPDATE account_events SET reason = 'spam', target_type = 'observation', target_id = 'o1' WHERE id = 'e2'")
        .execute(&pool)
        .await
        .expect("moderation");

    sauvbusard_server::db::migrate(&pool)
        .await
        .expect("migrate to latest");

    let events: Vec<EventRow> = sqlx::query_as(
        "SELECT id, kind, reason, target_id, membership_card_reason FROM account_events ORDER BY id",
    )
    .fetch_all(&pool)
    .await
    .expect("events");
    assert_eq!(
        events,
        vec![
            (
                "e1".into(),
                "membership_card_requested".into(),
                None,
                None,
                Some("expired".into())
            ),
            (
                "e2".into(),
                "content_moderated".into(),
                Some("spam".into()),
                Some("o1".into()),
                None
            ),
        ]
    );
    sqlx::query("INSERT INTO account_events (id, user_id, kind, at, target_type, target_id) VALUES ('e3', 'u-old', 'token_created', '2026-03-01T00:00:00.000Z', 'personal_token', 't1')")
        .execute(&pool)
        .await
        .expect("token event");
    sqlx::query("INSERT INTO personal_tokens (id, account_id, name, token_hash, created_at, expires_at) VALUES ('t1', 'u-old', 'script', 'h', '2026-03-01T00:00:00.000Z', '2026-06-01T00:00:00.000Z')")
        .execute(&pool)
        .await
        .expect("token");
    for bad in ["", &"x".repeat(61)] {
        let refused = sqlx::query("INSERT INTO personal_tokens (id, account_id, name, token_hash, created_at, expires_at) VALUES ('t2', 'u-old', ?, 'h2', '2026-03-01T00:00:00.000Z', '2026-06-01T00:00:00.000Z')")
            .bind(bad)
            .execute(&pool)
            .await;
        assert!(refused.is_err(), "{bad:?}");
    }
    let violations: Vec<(String, i64, String, i64)> = sqlx::query_as("PRAGMA foreign_key_check")
        .fetch_all(&pool)
        .await
        .expect("fk check");
    assert!(violations.is_empty(), "{violations:?}");
    sqlx::query("DELETE FROM users WHERE id = 'u-old'")
        .execute(&pool)
        .await
        .expect("erase");
    let left: i64 = sqlx::query_scalar("SELECT COUNT(*) FROM personal_tokens")
        .fetch_one(&pool)
        .await
        .expect("count");
    assert_eq!(left, 0);
}

async fn active_manager(app: &TestApp, pseudonym: &str) -> (String, String) {
    let (id, token) = app.active_user(pseudonym).await;
    sqlx::query("UPDATE users SET role = 'data_manager' WHERE id = ?")
        .bind(&id)
        .execute(&app.state.pool)
        .await
        .expect("grade");
    (id, token)
}
