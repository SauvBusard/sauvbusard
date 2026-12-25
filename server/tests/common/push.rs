use super::*;
use axum::Router;
use axum::body::Bytes;
use axum::extract::{Request, State};
use axum::http::{Method, StatusCode, StatusCode as Code, Version};
use axum::response::{IntoResponse, Response};
use http_body_util::BodyExt;
use serde_json::{Value, json};
use std::collections::HashMap;
use std::sync::{Arc, Mutex};

pub const KEY_P8: &str = include_str!("../fixtures/apns_test_key.pem");
pub const PUBLIC_KEY: &str =
    "BAEPQdVGs7klyXje8XDqY1NIC1kuVNY2GO9/l9fHYLpZa04yw3+SXnT+LmAUbMemdMAkbJY4ni8zi7XLYsNYndw=";
pub const FCM_ACCOUNT: &str = include_str!("../fixtures/fcm_test_service_account.json");
pub const FCM_PUBLIC_KEY: &str = include_str!("../fixtures/fcm_test_public_key.b64");
pub const FCM_SEND_PATH: &str = "/v1/projects/sauvbusard-test/messages:send";
pub const KEY_ID: &str = "KEYID12345";
pub const TEAM_ID: &str = "TEAM123456";

#[derive(Clone, Debug)]
pub struct Hit {
    pub version: Version,
    pub path: String,
    pub headers: HashMap<String, String>,
    pub raw: String,
    pub body: Value,
}

#[derive(Clone, Default)]
pub struct Fake {
    pub hits: Arc<Mutex<Vec<Hit>>>,
    pub token_hits: Arc<Mutex<Vec<Hit>>>,
}

impl Fake {
    pub fn take(&self) -> Vec<Hit> {
        std::mem::take(&mut *self.hits.lock().unwrap())
    }

    pub fn take_token_requests(&self) -> Vec<Hit> {
        std::mem::take(&mut *self.token_hits.lock().unwrap())
    }
}

pub fn pending_of(hit: &Hit) -> i64 {
    match hit.body.get("message") {
        Some(m) => m["data"]["pending"].as_str().unwrap().parse().unwrap(),
        None => hit.body["pending"].as_i64().unwrap(),
    }
}

pub async fn fake_handler(State(fake): State<Fake>, req: Request) -> Response {
    let version = req.version();
    let path = req.uri().path().to_string();
    let headers = req
        .headers()
        .iter()
        .map(|(k, v)| (k.as_str().to_string(), v.to_str().unwrap_or("").to_string()))
        .collect();
    let bytes: Bytes = req.into_body().collect().await.unwrap().to_bytes();
    let body = serde_json::from_slice(&bytes).unwrap_or(Value::Null);
    let log = if path == "/token" {
        &fake.token_hits
    } else {
        &fake.hits
    };
    log.lock().unwrap().push(Hit {
        version,
        path: path.clone(),
        headers,
        raw: String::from_utf8_lossy(&bytes).to_string(),
        body: body.clone(),
    });
    let device = path.strip_prefix("/3/device/").unwrap_or("");
    let reason = |code: u16, reason: &str| {
        (
            Code::from_u16(code).unwrap(),
            axum::Json(json!({ "reason": reason })),
        )
            .into_response()
    };
    if device.starts_with("dead") {
        reason(410, "Unregistered")
    } else if device.starts_with("bad0") {
        reason(400, "BadDeviceToken")
    } else if device.starts_with("deaf") {
        reason(400, "DeviceTokenNotForTopic")
    } else if device.starts_with("fee1") {
        reason(400, "PayloadTooLarge")
    } else if path == "/token" {
        axum::Json(
            json!({"access_token": "ya29.test-access", "expires_in": 3599, "token_type": "Bearer"}),
        )
        .into_response()
    } else if path == FCM_SEND_PATH {
        fcm_reply(body["message"]["token"].as_str().unwrap_or(""))
    } else {
        Code::OK.into_response()
    }
}

pub fn fcm_reply(token: &str) -> Response {
    let error = |code: u16, status: &str, details: Value| {
        (
            Code::from_u16(code).unwrap(),
            axum::Json(json!({"error": {"code": code, "status": status, "message": "fake", "details": details}})),
        )
            .into_response()
    };
    if token.starts_with("gone404") {
        error(
            404,
            "NOT_FOUND",
            json!([{"@type": "type.googleapis.com/google.firebase.fcm.v1.FcmError", "errorCode": "UNREGISTERED"}]),
        )
    } else if token.starts_with("badtok") {
        error(
            400,
            "INVALID_ARGUMENT",
            json!([{"@type": "type.googleapis.com/google.rpc.BadRequest", "fieldViolations": [{"field": "message.token", "description": "Invalid registration token"}]}]),
        )
    } else if token.starts_with("badpay") {
        error(
            400,
            "INVALID_ARGUMENT",
            json!([{"@type": "type.googleapis.com/google.rpc.BadRequest", "fieldViolations": [{"field": "message.android.ttl"}]}]),
        )
    } else if token.starts_with("quota") {
        error(
            429,
            "RESOURCE_EXHAUSTED",
            json!([{"errorCode": "QUOTA_EXCEEDED"}]),
        )
    } else if token.starts_with("boom") {
        error(503, "UNAVAILABLE", json!([]))
    } else {
        axum::Json(json!({"name": "projects/sauvbusard-test/messages/1"})).into_response()
    }
}

pub async fn fake_server() -> (Fake, String) {
    let fake = Fake::default();
    let router = Router::new()
        .fallback(fake_handler)
        .with_state(fake.clone());
    let listener = tokio::net::TcpListener::bind("127.0.0.1:0").await.unwrap();
    let base = format!("http://{}", listener.local_addr().unwrap());
    tokio::spawn(async move { axum::serve(listener, router).await.unwrap() });
    (fake, base)
}

pub async fn push_app(apns: bool) -> (TestApp, Fake, String) {
    push_app_with(apns, apns).await
}

pub async fn push_app_with(apns: bool, fcm: bool) -> (TestApp, Fake, String) {
    let (fake, base) = fake_server().await;
    let key = format!("--apns-key-p8={KEY_P8}");
    let base_arg = format!("--apns-base-url={base}");
    let fcm_account = format!("--fcm-service-account-json={FCM_ACCOUNT}");
    let fcm_base = format!("--fcm-base-url={base}");
    let fcm_token_url = format!("--fcm-token-url={base}/token");
    let mut args = vec![base_arg.as_str(), fcm_base.as_str(), fcm_token_url.as_str()];
    if apns {
        args.extend([
            key.as_str(),
            "--apns-key-id",
            KEY_ID,
            "--apns-team-id",
            TEAM_ID,
        ]);
    }
    if fcm {
        args.push(fcm_account.as_str());
    }
    let app = TestApp::with_args(&args).await;
    app.seed().await;
    (app, fake, base)
}

pub fn fcm_token(prefix: &str, n: u32) -> String {
    format!("{prefix}:{n:0>8}_{}", "A".repeat(140))
}

pub fn apns_token(prefix: &str, n: u32) -> String {
    format!("{prefix}{:0>width$}", n, width = 64 - prefix.len())
}

pub async fn add_device(
    app: &TestApp,
    token: &str,
    platform: &str,
    value: &str,
) -> (StatusCode, Value) {
    let (s, _, v) = app
        .bearer(
            Method::POST,
            "/me/push-devices",
            token,
            Some(json!({"platform": platform, "token": value, "app_version": "0.2.0"})),
        )
        .await;
    (s, v)
}

pub async fn second_admin(app: &TestApp, pseudonym: &str) -> (String, String) {
    let (id, session) = app.active_user(pseudonym).await;
    sqlx::query("UPDATE users SET role = 'admin' WHERE id = ?")
        .bind(&id)
        .execute(&app.state.pool)
        .await
        .unwrap();
    (id, session)
}

pub async fn devices_of(app: &TestApp, account: &str) -> i64 {
    app.count(&format!(
        "SELECT COUNT(*) FROM push_devices WHERE account_id = '{account}'"
    ))
    .await
}

pub async fn quiet(app: &TestApp, fake: &Fake) {
    app.state.push.flush().await;
    fake.take();
}
