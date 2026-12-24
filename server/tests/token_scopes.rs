mod common;

use axum::http::{Method, StatusCode, header};
use common::*;
use serde_json::{Value, json};

struct Reply {
    status: StatusCode,
    etag: Option<String>,
    body: Value,
}

async fn pat(app: &TestApp, user: &str, name: &str, scopes: Option<Value>) -> String {
    let mut body = json!({"name": name, "password": PASSWORD});
    if user == ADMIN {
        body["code"] = json!(app.totp(TOTP_SECRET, 0));
    }
    if let Some(s) = scopes {
        body["scopes"] = s;
    }
    sqlx::query("UPDATE users SET role = 'data_manager' WHERE id = ? AND role <> 'admin'")
        .bind(user)
        .execute(&app.state.pool)
        .await
        .expect("grade");
    let (s, v) = app.post("/me/tokens", user, body).await;
    assert_eq!(s, StatusCode::CREATED, "{v}");
    v["token"].as_str().expect("token").to_string()
}

async fn writer(app: &TestApp, user: &str) -> String {
    pat(app, user, "assistant MCP", Some(json!(["read", "write"]))).await
}

async fn call(
    app: &TestApp,
    method: Method,
    path: &str,
    token: &str,
    if_match: Option<&str>,
    body: Option<Value>,
) -> Reply {
    let auth = format!("Bearer {token}");
    let mut headers = vec![("authorization", auth.as_str())];
    if let Some(m) = if_match {
        headers.push(("if-match", m));
    }
    let (status, h, body) = app
        .send_h(method, &format!("/api/v1{path}"), &headers, body)
        .await;
    Reply {
        status,
        etag: h
            .get(header::ETAG)
            .map(|v| v.to_str().expect("etag").to_string()),
        body,
    }
}

fn code(r: &Reply) -> &str {
    r.body["code"].as_str().unwrap_or_default()
}

const NEW_OBS: &str = "01900000-0000-7000-8000-000000009001";

#[tokio::test]
async fn tokens_are_read_only_unless_write_is_ticked() {
    let app = TestApp::seeded().await;
    sqlx::query("UPDATE users SET role = 'data_manager' WHERE id = ?")
        .bind(ALICE)
        .execute(&app.state.pool)
        .await
        .expect("grade");
    let (s, v) = app
        .post(
            "/me/tokens",
            ALICE,
            json!({"name": "défaut", "password": PASSWORD}),
        )
        .await;
    assert_eq!(s, StatusCode::CREATED);
    assert_eq!(v["scopes"], json!(["read"]));
    for bad in [json!(["write"]), json!(["read", "admin"]), json!([])] {
        let (s, v) = app
            .post(
                "/me/tokens",
                ALICE,
                json!({"name": "x", "password": PASSWORD, "scopes": bad}),
            )
            .await;
        assert_eq!(s, StatusCode::UNPROCESSABLE_ENTITY, "{bad}");
        assert_eq!(v["errors"][0]["field"], "scopes", "{v}");
    }
    writer(&app, ALICE).await;
    let (_, list) = app.get("/me/tokens", ALICE).await;
    let mut scopes: Vec<Value> = list
        .as_array()
        .expect("list")
        .iter()
        .map(|t| t["scopes"].clone())
        .collect();
    scopes.sort_by_key(|v| v.as_array().map_or(0, Vec::len));
    assert_eq!(scopes, vec![json!(["read"]), json!(["read", "write"])]);
}

#[tokio::test]
async fn read_token_reads_live_items_but_cannot_write() {
    let app = TestApp::seeded().await;
    let token = pat(&app, ALICE, "lecture", None).await;
    let r = call(
        &app,
        Method::GET,
        &format!("/observations/{OBS_PLAIN}"),
        &token,
        None,
        None,
    )
    .await;
    assert_eq!(r.status, StatusCode::OK);
    assert!(r.etag.is_some());
    let r = call(
        &app,
        Method::GET,
        &format!("/nests/{NEST}"),
        &token,
        None,
        None,
    )
    .await;
    assert_eq!(r.status, StatusCode::OK);
    let r = call(
        &app,
        Method::GET,
        "/observations?mine=true",
        &token,
        None,
        None,
    )
    .await;
    assert_eq!(r.status, StatusCode::OK);
    assert!(
        r.body["items"]
            .as_array()
            .expect("items")
            .iter()
            .all(|o| o["author_id"] == ALICE)
    );
    let r = call(&app, Method::GET, "/nests?mine=true", &token, None, None).await;
    assert_eq!(r.status, StatusCode::OK);
    let r = call(
        &app,
        Method::POST,
        "/observations",
        &token,
        None,
        Some(obs(NEW_OBS, "2026-05-14T08:00:00.000Z")),
    )
    .await;
    assert_eq!(
        (r.status, code(&r)),
        (StatusCode::FORBIDDEN, "token_scope_insufficient")
    );
    let r = call(
        &app,
        Method::DELETE,
        &format!("/observations/{OBS_PLAIN}"),
        &token,
        None,
        None,
    )
    .await;
    assert_eq!(
        (r.status, code(&r)),
        (StatusCode::FORBIDDEN, "token_scope_insufficient")
    );
    assert_eq!(
        app.count(&format!(
            "SELECT COUNT(*) FROM observations WHERE id = '{OBS_PLAIN}' AND deleted_at IS NULL"
        ))
        .await,
        1
    );
}

#[tokio::test]
async fn write_token_manages_own_data_with_etag_and_journal() {
    let app = TestApp::seeded().await;
    let token = writer(&app, ALICE).await;
    let r = call(
        &app,
        Method::POST,
        "/observations",
        &token,
        None,
        Some(obs(NEW_OBS, "2026-05-14T08:00:00.000Z")),
    )
    .await;
    assert_eq!(r.status, StatusCode::CREATED, "{}", r.body);
    assert_eq!(r.body["author_id"], ALICE);

    let path = format!("/observations/{NEW_OBS}");
    let got = call(&app, Method::GET, &path, &token, None, None).await;
    let etag = got.etag.clone().expect("etag");
    let mut body = got.body.clone();
    body["breeding_index"] = json!(2);
    let r = call(
        &app,
        Method::PUT,
        &path,
        &token,
        Some(&etag),
        Some(body.clone()),
    )
    .await;
    assert_eq!(r.status, StatusCode::OK, "{}", r.body);
    assert_eq!(r.body["breeding_index"], 2);

    body["breeding_index"] = json!(4);
    let r = call(&app, Method::PUT, &path, &token, Some(&etag), Some(body)).await;
    assert_eq!(
        (r.status, code(&r)),
        (StatusCode::PRECONDITION_FAILED, "stale")
    );

    let r = call(&app, Method::DELETE, &path, &token, None, None).await;
    assert_eq!(r.status, StatusCode::NO_CONTENT);
    let r = call(
        &app,
        Method::POST,
        &format!("/trash/observation/{NEW_OBS}/restore"),
        &token,
        None,
        None,
    )
    .await;
    assert_eq!(r.status, StatusCode::NO_CONTENT, "{}", r.body);
    let r = call(
        &app,
        Method::DELETE,
        &format!("/trash/observation/{NEW_OBS}"),
        &token,
        None,
        None,
    )
    .await;
    assert_eq!(
        (r.status, code(&r)),
        (StatusCode::FORBIDDEN, "personal_token_not_allowed")
    );

    let (s, events) = app.get("/me/security-events", ALICE).await;
    assert_eq!(s, StatusCode::OK);
    let writes: Vec<(String, String, String)> = events
        .as_array()
        .expect("events")
        .iter()
        .filter(|e| e["kind"] == "token_write")
        .map(|e| {
            assert_eq!(e["token_name"], "assistant MCP");
            assert_eq!(e["target_id"], NEW_OBS);
            assert_eq!(e["by_admin"], false);
            (
                e["token_action"].as_str().expect("action").to_string(),
                e["target_type"].as_str().expect("type").to_string(),
                e["at"].as_str().expect("at").to_string(),
            )
        })
        .collect();
    let mut actions: Vec<&str> = writes.iter().map(|w| w.0.as_str()).collect();
    actions.sort_unstable();
    assert_eq!(actions, ["create", "restore", "trash", "update"]);
    assert!(writes.iter().all(|w| w.1 == "observation"));
}

#[tokio::test]
async fn write_token_keeps_the_normal_rights_and_visits_work() {
    let app = TestApp::seeded().await;
    let bob = writer(&app, BOB).await;
    let got = call(
        &app,
        Method::GET,
        &format!("/observations/{OBS_PLAIN}"),
        &bob,
        None,
        None,
    )
    .await;
    assert_eq!(got.status, StatusCode::OK);
    let mut body = got.body.clone();
    body["notes"] = json!("pas à moi");
    let r = call(
        &app,
        Method::PUT,
        &format!("/observations/{OBS_PLAIN}"),
        &bob,
        got.etag.as_deref(),
        Some(body),
    )
    .await;
    assert_eq!(r.status, StatusCode::FORBIDDEN, "{}", r.body);
    let r = call(
        &app,
        Method::DELETE,
        &format!("/observations/{OBS_PLAIN}"),
        &bob,
        None,
        None,
    )
    .await;
    assert!(
        matches!(r.status, StatusCode::FORBIDDEN | StatusCode::NOT_FOUND),
        "{}",
        r.status
    );

    let alice = writer(&app, ALICE).await;
    let visit = "01900000-0000-7000-8000-000000009401";
    let r = call(
        &app,
        Method::POST,
        &format!("/nests/{NEST}/visits"),
        &alice,
        None,
        Some(json!({
            "id": visit,
            "created_at": "2026-06-01T08:00:00.000Z",
            "updated_at": "2026-06-01T08:00:00.000Z",
            "nest_id": NEST,
            "visited_at": "2026-06-01T08:00:00.000Z",
            "eggs_seen": 3,
        })),
    )
    .await;
    assert_eq!(r.status, StatusCode::CREATED, "{}", r.body);
    let r = call(
        &app,
        Method::GET,
        &format!("/nests/{NEST}/visits"),
        &alice,
        None,
        None,
    )
    .await;
    assert_eq!(r.status, StatusCode::OK);
    assert_eq!(
        app.count(&format!(
            "SELECT COUNT(*) FROM account_events WHERE kind = 'token_write' AND target_type = 'nest_visit' AND target_id = '{visit}' AND token_action = 'create'"
        ))
        .await,
        1
    );
}

#[tokio::test]
async fn admin_token_cannot_use_two_factor_rights() {
    let app = TestApp::seeded().await;
    let token = writer(&app, ADMIN).await;
    let r = call(
        &app,
        Method::DELETE,
        &format!("/observations/{OBS_BOB}"),
        &token,
        None,
        None,
    )
    .await;
    assert_eq!(
        (r.status, code(&r)),
        (StatusCode::FORBIDDEN, "mfa_enrolment_required")
    );
    let got = call(
        &app,
        Method::GET,
        &format!("/nests/{NEST}"),
        &token,
        None,
        None,
    )
    .await;
    let mut body = got.body.clone();
    body["remarks"] = json!("par un admin sans 2FA");
    let r = call(
        &app,
        Method::PUT,
        &format!("/nests/{NEST}"),
        &token,
        got.etag.as_deref(),
        Some(body),
    )
    .await;
    assert_eq!(
        (r.status, code(&r)),
        (StatusCode::FORBIDDEN, "mfa_enrolment_required"),
        "{}",
        r.body
    );
    assert_eq!(
        app.count(&format!(
            "SELECT COUNT(*) FROM observations WHERE id = '{OBS_BOB}' AND deleted_at IS NULL"
        ))
        .await,
        1
    );
    assert_eq!(
        app.count("SELECT COUNT(*) FROM account_events WHERE kind = 'token_write'")
            .await,
        0
    );
}

#[tokio::test]
async fn write_token_never_reaches_account_security_or_admin_routes() {
    let app = TestApp::seeded().await;
    let token = writer(&app, ADMIN).await;
    let routes: Vec<(Method, String, Option<Value>)> = vec![
        (Method::GET, "/me".into(), None),
        (Method::PATCH, "/me".into(), Some(json!({"locale": "en"}))),
        (
            Method::DELETE,
            "/me".into(),
            Some(json!({"password": PASSWORD, "observations": "delete"})),
        ),
        (
            Method::POST,
            "/me/password".into(),
            Some(json!({"current_password": PASSWORD, "new_password": "another-password-2"})),
        ),
        (Method::POST, "/me/2fa/setup".into(), Some(json!({}))),
        (Method::POST, "/me/2fa/disable".into(), Some(json!({}))),
        (Method::POST, "/me/recovery-codes".into(), Some(json!({}))),
        (Method::GET, "/me/tokens".into(), None),
        (
            Method::POST,
            "/me/tokens".into(),
            Some(json!({"name": "rebond", "password": PASSWORD, "scopes": ["read", "write"]})),
        ),
        (Method::DELETE, format!("/me/tokens/{}", uid(1)), None),
        (Method::GET, "/me/sessions".into(), None),
        (Method::GET, "/me/export".into(), None),
        (Method::GET, "/me/security-events".into(), None),
        (Method::PUT, "/me/membership-card".into(), Some(json!({}))),
        (Method::DELETE, "/me/trash".into(), None),
        (Method::GET, "/admin/users".into(), None),
        (
            Method::PUT,
            format!("/admin/users/{BOB}/status"),
            Some(json!({"status": "suspended"})),
        ),
        (
            Method::PUT,
            format!("/admin/users/{BOB}/role"),
            Some(json!({"role": "admin"})),
        ),
        (Method::DELETE, format!("/admin/users/{BOB}/2fa"), None),
        (Method::GET, "/admin/trash".into(), None),
        (Method::POST, "/sync/push".into(), Some(json!({}))),
        (Method::GET, "/sync/pull".into(), None),
        (
            Method::POST,
            "/batch".into(),
            Some(json!({"operations": []})),
        ),
        (Method::GET, "/search?q=nid".into(), None),
        (Method::GET, "/media".into(), None),
        (
            Method::DELETE,
            format!("/trash/observation/{OBS_BOB}"),
            None,
        ),
        (
            Method::POST,
            format!("/trash/photo/{PHOTO_BOB}/restore"),
            None,
        ),
        (
            Method::POST,
            "/sectors".into(),
            Some(json!({"name": "secteur"})),
        ),
    ];
    for (method, path, body) in routes {
        let r = call(&app, method.clone(), &path, &token, None, body).await;
        assert_eq!(
            (r.status, code(&r)),
            (StatusCode::FORBIDDEN, "personal_token_not_allowed"),
            "{method} {path}"
        );
    }
    assert_eq!(
        app.count(&format!(
            "SELECT COUNT(*) FROM users WHERE id = '{BOB}' AND role = 'confirmed_observer' AND status = 'active'"
        ))
        .await,
        1
    );
    assert_eq!(app.count("SELECT COUNT(*) FROM personal_tokens").await, 1);
}

#[tokio::test]
async fn token_writes_are_rate_limited_per_token() {
    let app = TestApp::seeded().await;
    let token = writer(&app, ALICE).await;
    let path = format!("/observations/{OBS_PLAIN}");
    for _ in 0..sauvbusard_server::auth::pat::WRITE_LIMIT {
        let r = call(
            &app,
            Method::PUT,
            &path,
            &token,
            None,
            Some(json!({"id": "autre"})),
        )
        .await;
        assert_eq!(r.status, StatusCode::UNPROCESSABLE_ENTITY);
    }
    let r = call(
        &app,
        Method::PUT,
        &path,
        &token,
        None,
        Some(json!({"id": "autre"})),
    )
    .await;
    assert_eq!(r.status, StatusCode::TOO_MANY_REQUESTS);
    let r = call(&app, Method::GET, &path, &token, None, None).await;
    assert_eq!(r.status, StatusCode::OK);
    let other = writer(&app, ALICE).await;
    let r = call(
        &app,
        Method::PUT,
        &path,
        &other,
        None,
        Some(json!({"id": "autre"})),
    )
    .await;
    assert_eq!(r.status, StatusCode::UNPROCESSABLE_ENTITY);
}

#[tokio::test]
async fn revoked_write_token_stops_writing() {
    let app = TestApp::seeded().await;
    let token = writer(&app, ALICE).await;
    let (_, list) = app.get("/me/tokens", ALICE).await;
    let id = list[0]["id"].as_str().expect("id").to_string();
    assert_eq!(
        app.delete(&format!("/me/tokens/{id}"), ALICE).await,
        StatusCode::NO_CONTENT
    );
    let r = call(
        &app,
        Method::POST,
        "/observations",
        &token,
        None,
        Some(obs(NEW_OBS, "2026-05-14T08:00:00.000Z")),
    )
    .await;
    assert_eq!(r.status, StatusCode::UNAUTHORIZED);
}
