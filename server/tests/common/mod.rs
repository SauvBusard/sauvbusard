#![allow(dead_code)]

pub mod media;
pub mod push;

use axum::Router;
use axum::body::Body;
use axum::extract::connect_info::MockConnectInfo;
use axum::http::{HeaderMap, Method, Request, StatusCode, header};
use clap::Parser;
use http_body_util::BodyExt;
use sauvbusard_server::app::AppState;
use sauvbusard_server::auth::token;
use sauvbusard_server::config::Cli;
use sauvbusard_server::{db, photos, routes, seed};
use serde_json::{Value, json};
use std::net::SocketAddr;
use std::sync::Arc;
use tower::ServiceExt;

pub const ADMIN: &str = "01900000-0000-7000-8000-000000000001";
pub const COORD: &str = "01900000-0000-7000-8000-000000000002";
pub const ALICE: &str = "01900000-0000-7000-8000-000000000003";
pub const BOB: &str = "01900000-0000-7000-8000-000000000004";
pub const SECTOR: &str = "01900000-0000-7000-8000-000000000101";
pub const NEST: &str = "01900000-0000-7000-8000-000000000301";
pub const OBS_SENSITIVE: &str = "01900000-0000-7000-8000-000000000201";
pub const OBS_PLAIN: &str = "01900000-0000-7000-8000-000000000202";
pub const OBS_BOB: &str = "01900000-0000-7000-8000-000000000211";
pub const PASSWORD: &str = "fixture-password-1";
pub const SECRET: &str = "test-secret-test-secret-test-secret-0000";
pub const ACCOUNT_KEY: &str = "MDEyMzQ1Njc4OWFiY2RlZjAxMjM0NTY3ODlhYmNkZWY=";
pub const TOTP_SECRET: &[u8] = b"12345678901234567890";

pub struct TestApp {
    pub state: AppState,
    pub router: Router,
    pub dir: tempfile::TempDir,
}

pub fn config_args(dir: &std::path::Path, extra: &[&str]) -> Cli {
    let db = format!("sqlite://{}/test.db", dir.display());
    let photos = format!("{}/photos", dir.display());
    let defaults = [
        ("--database-url", db),
        ("--photo-dir", photos),
        ("--media-upload-dir", format!("{}/uploads", dir.display())),
        ("--jwt-secret", SECRET.to_string()),
        ("--account-secrets-key", ACCOUNT_KEY.to_string()),
        ("--auth-rate-limit-per-min", "10000".to_string()),
        (
            "--registration-requires-membership-card",
            "false".to_string(),
        ),
        (
            "--privacy-contact-email",
            "privacy@example.test".to_string(),
        ),
    ];
    let mut args = vec!["sauvbusard-server".to_string()];
    for (flag, value) in defaults {
        if !extra.contains(&flag) {
            args.push(flag.to_string());
            args.push(value);
        }
    }
    args.extend(extra.iter().map(|s| s.to_string()));
    Cli::try_parse_from(args).expect("config")
}

impl TestApp {
    pub async fn new() -> Self {
        Self::with_args(&[]).await
    }

    pub async fn with_args(extra: &[&str]) -> Self {
        let dir = tempfile::tempdir().expect("tempdir");
        let cli = config_args(dir.path(), extra);
        let pool = db::connect(&cli.config.database_url).await.expect("db");
        db::migrate(&pool).await.expect("migrate");
        let store = photos::from_config(&cli.config).expect("photos");
        let state = AppState::new(pool, cli.config, store);
        let router = routes::app(state.clone())
            .layer(MockConnectInfo(SocketAddr::from(([127, 0, 0, 1], 4000))));
        Self { state, router, dir }
    }

    pub async fn seeded_with_store(
        wrap: impl FnOnce(Arc<dyn photos::PhotoStore>) -> Arc<dyn photos::PhotoStore>,
    ) -> Self {
        let dir = tempfile::tempdir().expect("tempdir");
        let cli = config_args(dir.path(), &[]);
        let pool = db::connect(&cli.config.database_url).await.expect("db");
        db::migrate(&pool).await.expect("migrate");
        let store = wrap(photos::from_config(&cli.config).expect("photos"));
        let state = AppState::new(pool, cli.config, store);
        let router = routes::app(state.clone())
            .layer(MockConnectInfo(SocketAddr::from(([127, 0, 0, 1], 4000))));
        let app = Self { state, router, dir };
        app.seed().await;
        app
    }

    pub async fn seeded() -> Self {
        let app = Self::new().await;
        app.seed().await;
        app
    }

    pub async fn seed(&self) {
        let doc: Value =
            serde_json::from_str(include_str!("../fixtures/seed_min.json")).expect("fixture");
        seed::run(&self.state, &doc).await.expect("seed");
    }

    pub fn with_national_template(mut self, bytes: Vec<u8>) -> Self {
        self.state.national_template = Box::leak(bytes.into_boxed_slice());
        self.router = routes::app(self.state.clone())
            .layer(MockConnectInfo(SocketAddr::from(([127, 0, 0, 1], 4000))));
        self
    }

    pub fn reconfigured(&self, extra: &[&str]) -> TestApp {
        let cli = config_args(self.dir.path(), extra);
        let store = photos::from_config(&cli.config).expect("photos");
        let state = AppState::new(self.state.pool.clone(), cli.config, store);
        let router = routes::app(state.clone())
            .layer(MockConnectInfo(SocketAddr::from(([127, 0, 0, 1], 4000))));
        let dir = tempfile::tempdir().expect("tempdir");
        TestApp { state, router, dir }
    }

    pub fn token(&self, user_id: &str) -> String {
        let role = match user_id {
            ADMIN => "admin",
            COORD => "confirmed_observer",
            _ => "confirmed_observer",
        };
        token::issue_access(SECRET.as_bytes(), user_id, role, user_id == ADMIN, "", 900)
            .expect("token")
    }

    pub fn token_without_mfa(&self, user_id: &str) -> String {
        let role = match user_id {
            ADMIN => "admin",
            COORD => "confirmed_observer",
            _ => "confirmed_observer",
        };
        token::issue_access(SECRET.as_bytes(), user_id, role, false, "", 900).expect("token")
    }

    pub async fn count(&self, sql: &str) -> i64 {
        sqlx::query_scalar(sqlx::AssertSqlSafe(sql.to_string()))
            .fetch_one(&self.state.pool)
            .await
            .expect("count")
    }

    pub async fn insert_photo(
        &self,
        id: &str,
        observation: Option<&str>,
        nest: Option<&str>,
        author: &str,
    ) {
        use sauvbusard_server::photos::{full_key, thumb_key};
        sqlx::query("INSERT INTO photos (id, observation_id, nest_id, author_id, width, height, bytes, created_at) VALUES (?, ?, ?, ?, 10, 10, 100, '2026-05-14T10:00:00.000Z')")
            .bind(id)
            .bind(observation)
            .bind(nest)
            .bind(author)
            .execute(&self.state.pool)
            .await
            .expect("photo");
        for key in [full_key(id), thumb_key(id)] {
            self.state
                .photos
                .put(&key, bytes::Bytes::from_static(b"jpeg"))
                .await
                .expect("put");
        }
    }

    pub async fn insert_video(
        &self,
        id: &str,
        observation: &str,
        author: &str,
        bytes: i64,
        poster: i64,
    ) {
        sqlx::query("INSERT INTO videos (id, observation_id, author_id, status, bytes, received_bytes, sha256, width, height, rotation, duration_ms, frame_rate, codec, poster_width, poster_height, poster_bytes, created_at, updated_at, ready_at) VALUES (?, ?, ?, 'ready', ?, ?, ?, 640, 480, 0, 5000, 25.0, 'h264', 320, 240, ?, '2026-05-14T10:00:00.000Z', '2026-05-14T10:00:00.000Z', '2026-05-14T10:00:00.000Z')")
            .bind(id)
            .bind(observation)
            .bind(author)
            .bind(bytes)
            .bind(bytes)
            .bind("0".repeat(64))
            .bind(poster)
            .execute(&self.state.pool)
            .await
            .expect("video");
    }

    pub async fn send(
        &self,
        method: Method,
        path: &str,
        token: Option<&str>,
        body: Option<Value>,
    ) -> (StatusCode, HeaderMap, Value) {
        let (status, headers, bytes) = self
            .send_raw(
                method,
                path,
                token,
                body.map(|b| ("application/json".to_string(), b.to_string().into_bytes())),
            )
            .await;
        let value = serde_json::from_slice(&bytes).unwrap_or(Value::Null);
        (status, headers, value)
    }

    pub async fn send_raw(
        &self,
        method: Method,
        path: &str,
        token: Option<&str>,
        body: Option<(String, Vec<u8>)>,
    ) -> (StatusCode, HeaderMap, Vec<u8>) {
        let mut req = Request::builder().method(method).uri(path);
        if let Some(t) = token {
            req = req.header(header::AUTHORIZATION, format!("Bearer {t}"));
        }
        let req = match body {
            Some((ct, bytes)) => req.header(header::CONTENT_TYPE, ct).body(Body::from(bytes)),
            None => req.body(Body::empty()),
        }
        .expect("request");
        let res = self.router.clone().oneshot(req).await.expect("response");
        let status = res.status();
        let headers = res.headers().clone();
        let bytes = res
            .into_body()
            .collect()
            .await
            .expect("body")
            .to_bytes()
            .to_vec();
        (status, headers, bytes)
    }

    pub async fn send_h(
        &self,
        method: Method,
        path: &str,
        headers: &[(&str, &str)],
        body: Option<Value>,
    ) -> (StatusCode, HeaderMap, Value) {
        let mut req = Request::builder().method(method).uri(path);
        for (k, v) in headers {
            req = req.header(*k, *v);
        }
        let req = match body {
            Some(b) => req
                .header(header::CONTENT_TYPE, "application/json")
                .body(Body::from(b.to_string())),
            None => req.body(Body::empty()),
        }
        .expect("request");
        let res = self.router.clone().oneshot(req).await.expect("response");
        let status = res.status();
        let headers = res.headers().clone();
        let bytes = res.into_body().collect().await.expect("body").to_bytes();
        (
            status,
            headers,
            serde_json::from_slice(&bytes).unwrap_or(Value::Null),
        )
    }

    pub async fn get(&self, path: &str, user: &str) -> (StatusCode, Value) {
        let t = self.token(user);
        let (s, _, v) = self
            .send(Method::GET, &format!("/api/v1{path}"), Some(&t), None)
            .await;
        (s, v)
    }

    pub async fn post(&self, path: &str, user: &str, body: Value) -> (StatusCode, Value) {
        let t = self.token(user);
        let (s, _, v) = self
            .send(
                Method::POST,
                &format!("/api/v1{path}"),
                Some(&t),
                Some(body),
            )
            .await;
        (s, v)
    }

    pub async fn put(&self, path: &str, user: &str, body: Value) -> (StatusCode, Value) {
        let t = self.token(user);
        let (s, _, v) = self
            .send(Method::PUT, &format!("/api/v1{path}"), Some(&t), Some(body))
            .await;
        (s, v)
    }

    pub async fn delete(&self, path: &str, user: &str) -> StatusCode {
        let t = self.token(user);
        self.send(Method::DELETE, &format!("/api/v1{path}"), Some(&t), None)
            .await
            .0
    }

    pub async fn anon(
        &self,
        method: Method,
        path: &str,
        body: Option<Value>,
    ) -> (StatusCode, HeaderMap, Value) {
        self.send(method, &format!("/api/v1{path}"), None, body)
            .await
    }

    pub async fn register(&self, pseudonym: &str) -> (StatusCode, Value) {
        let (s, _, v) = self
            .anon(
                Method::POST,
                "/auth/register",
                Some(json!({
                    "pseudonym": pseudonym,
                    "password": PASSWORD,
                    "first_name": "Prénom",
                    "last_name": "Fictif",
                    "email": format!("{}@example.test", pseudonym.to_lowercase()),
                    "accepted_privacy_policy_version": self.state.config.privacy_policy_version,
                    "accepted_terms_version": self.state.config.terms_version,
                })),
            )
            .await;
        (s, v)
    }

    pub async fn register_active(&self, pseudonym: &str) -> (StatusCode, Value) {
        let (s, v) = self.register(pseudonym).await;
        self.set_status(v["user"]["id"].as_str().expect("id"), "active")
            .await;
        (s, v)
    }

    pub async fn set_status(&self, user_id: &str, status: &str) {
        sqlx::query("UPDATE users SET status = ?, role = CASE role WHEN 'observer' THEN 'confirmed_observer' ELSE role END WHERE id = ?")
            .bind(status)
            .bind(user_id)
            .execute(&self.state.pool)
            .await
            .expect("status");
    }

    pub async fn login(&self, pseudonym: &str, password: &str) -> (StatusCode, HeaderMap, Value) {
        self.anon(
            Method::POST,
            "/auth/login",
            Some(json!({"login": pseudonym, "password": password})),
        )
        .await
    }

    pub async fn bearer(
        &self,
        method: Method,
        path: &str,
        token: &str,
        body: Option<Value>,
    ) -> (StatusCode, HeaderMap, Value) {
        self.send(method, &format!("/api/v1{path}"), Some(token), body)
            .await
    }

    pub fn totp(&self, secret: &[u8], offset_steps: i64) -> String {
        use sauvbusard_server::auth::crypto::{totp_code, totp_step};
        totp_code(
            secret,
            totp_step(self.state.clock.now().timestamp()) + offset_steps,
        )
    }
}

pub fn obs(id: &str, updated_at: &str) -> Value {
    json!({
        "id": id,
        "created_at": updated_at,
        "updated_at": updated_at,
        "observed_at": "2026-05-14T09:32:00+02:00",
        "lat": 48.69012,
        "lon": 6.18234,
        "location_source": "gps",
        "species": "pygargus",
        "sex": "male",
        "breeding_index": 1,
        "tag_status": "undefined",
        "melanistic": false,
        "count": 1,
        "notes": "",
    })
}

pub fn nest(id: &str, updated_at: &str) -> Value {
    json!({
        "id": id,
        "created_at": updated_at,
        "updated_at": updated_at,
        "species": "pygargus",
        "season_year": 2026,
        "sheet_type": "NID",
        "nest_type": "birth",
        "status": "suspected",
        "lat": 48.69012,
        "lon": 6.18234,
        "harvest_precision": "exact",
        "drone_used": false,
        "drone_flights": 0,
        "protection_method": "NON",
        "stakes": false,
        "protection_moves": [],
        "male_identity": "unknown",
        "male_melanistic": false,
        "female_identity": "unknown",
        "female_melanistic": false,
        "farmer_agreement": "pending",
    })
}

pub fn uid(n: u32) -> String {
    format!("01900000-0000-7000-8000-{n:012}")
}

pub const PHOTO_BOB: &str = "01900000-0000-7000-8000-000000000611";
pub const PHOTO_ALICE: &str = "01900000-0000-7000-8000-000000000612";
pub const VIDEO_BOB: &str = "01900000-0000-7000-8000-000000000621";

impl TestApp {
    pub async fn active_user(&self, pseudonym: &str) -> (String, String) {
        let (_, v) = self.register_active(pseudonym).await;
        (
            v["user"]["id"].as_str().expect("id").to_string(),
            v["access_token"].as_str().expect("token").to_string(),
        )
    }

    pub async fn report_as(
        &self,
        token: &str,
        id: &str,
        target_type: &str,
        target_id: &str,
        reason: &str,
    ) -> (StatusCode, Value) {
        let (s, _, v) = self
            .bearer(
                Method::POST,
                "/reports",
                token,
                Some(json!({"id": id, "target_type": target_type, "target_id": target_id, "reason": reason})),
            )
            .await;
        (s, v)
    }

    pub async fn report_from(
        &self,
        user: &str,
        n: u32,
        target_type: &str,
        target_id: &str,
    ) -> (StatusCode, Value) {
        let t = self.token(user);
        self.report_as(&t, &uid(70000 + n), target_type, target_id, "inappropriate")
            .await
    }

    pub async fn photo_status(&self, id: &str, token: &str) -> StatusCode {
        self.bearer(
            Method::GET,
            &format!("/photos/{id}?size=thumb"),
            token,
            None,
        )
        .await
        .0
    }

    pub async fn resolve(
        &self,
        target_type: &str,
        target_id: &str,
        decision: &str,
    ) -> (StatusCode, Value) {
        self.post(
            "/admin/reports/resolve",
            ADMIN,
            json!({"target_type": target_type, "target_id": target_id, "decision": decision, "reason": "inappropriate"}),
        )
        .await
    }

    pub async fn member_token(&self) -> String {
        let id: Option<String> = sqlx::query_scalar(
            "SELECT id FROM users WHERE status = 'active' AND deletion_due_at IS NULL ORDER BY id LIMIT 1",
        )
        .fetch_optional(&self.state.pool)
        .await
        .expect("member");
        match id {
            Some(id) => self.token(&id),
            None => self.active_user("membre_lecteur").await.1,
        }
    }

    pub async fn member_get(&self, path: &str) -> (StatusCode, HeaderMap, Value) {
        let token = self.member_token().await;
        self.bearer(Method::GET, path, &token, None).await
    }

    pub async fn status_of(&self, user: &str) -> String {
        sqlx::query_scalar("SELECT status FROM users WHERE id = ?")
            .bind(user)
            .fetch_one(&self.state.pool)
            .await
            .expect("status")
    }
}
