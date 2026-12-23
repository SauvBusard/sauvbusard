mod common;

use axum::Router;
use axum::body::Bytes;
use axum::extract::State;
use axum::http::{HeaderMap, Method, StatusCode, Uri};
use base64::Engine;
use base64::engine::general_purpose::STANDARD;
use chrono::Duration;
use common::media::{CLIP, PHOTO_420, contains, exif, insert_after_soi, multipart};
use common::*;
use sauvbusard_server::retention;
use serde_json::{Value, json};
use std::sync::atomic::{AtomicUsize, Ordering};
use std::sync::{Arc, Mutex};

const TOKEN: &str = "test-only-feedback-token-0000";
const URL: &str = "/api/v1/feedback";

#[derive(Clone, Debug)]
struct Recorded {
    method: Method,
    path: String,
    authorization: String,
    body: Value,
}

#[derive(Clone, Default)]
struct Fake {
    log: Arc<Mutex<Vec<Recorded>>>,
    issues: Arc<AtomicUsize>,
    fail: Arc<AtomicUsize>,
}

impl Fake {
    fn requests(&self) -> Vec<Recorded> {
        self.log.lock().unwrap().clone()
    }
    fn issues(&self) -> Vec<Recorded> {
        self.requests()
            .into_iter()
            .filter(|r| r.path.ends_with("/issues"))
            .collect()
    }
    fn files(&self) -> Vec<Recorded> {
        self.requests()
            .into_iter()
            .filter(|r| r.path.contains("/contents/"))
            .collect()
    }
}

async fn fake_handler(
    State(fake): State<Fake>,
    method: Method,
    uri: Uri,
    headers: HeaderMap,
    body: Bytes,
) -> (StatusCode, axum::Json<Value>) {
    let path = uri.path().to_string();
    fake.log.lock().unwrap().push(Recorded {
        method: method.clone(),
        path: path.clone(),
        authorization: headers
            .get("authorization")
            .and_then(|v| v.to_str().ok())
            .unwrap_or("")
            .to_string(),
        body: serde_json::from_slice(&body).unwrap_or(Value::Null),
    });
    if fake.fail.load(Ordering::SeqCst) > 0 {
        fake.fail.fetch_sub(1, Ordering::SeqCst);
        return (
            StatusCode::BAD_GATEWAY,
            axum::Json(json!({"message": "down"})),
        );
    }
    if let Some(file) = path.strip_prefix("/repos/SauvBusard/retours/contents/") {
        return (
            StatusCode::CREATED,
            axum::Json(
                json!({"content": {"html_url": format!("https://github.com/SauvBusard/retours/blob/main/{file}")}}),
            ),
        );
    }
    if path == "/repos/SauvBusard/retours/issues" && method == Method::POST {
        let n = fake.issues.fetch_add(1, Ordering::SeqCst) + 1;
        return (
            StatusCode::CREATED,
            axum::Json(
                json!({"number": n, "html_url": format!("https://github.com/SauvBusard/retours/issues/{n}")}),
            ),
        );
    }
    (
        StatusCode::NOT_FOUND,
        axum::Json(json!({"message": "Not Found"})),
    )
}

async fn start_fake() -> (Fake, String) {
    let fake = Fake::default();
    let router = Router::new()
        .fallback(fake_handler)
        .with_state(fake.clone());
    let listener = tokio::net::TcpListener::bind("127.0.0.1:0").await.unwrap();
    let addr = listener.local_addr().unwrap();
    tokio::spawn(async move { axum::serve(listener, router).await.unwrap() });
    (fake, format!("http://{addr}"))
}

async fn app_with_fake() -> (TestApp, Fake) {
    let (fake, api) = start_fake().await;
    let app = TestApp::with_args(&[
        "--feedback-github-token",
        TOKEN,
        "--feedback-github-api",
        &api,
    ])
    .await;
    app.seed().await;
    (app, fake)
}

fn id(n: u32) -> String {
    format!("01900000-0000-7000-8000-{n:012}")
}

struct Form<'a> {
    id: String,
    category: &'a str,
    description: String,
    logs: Option<String>,
    context: String,
    media: Vec<Vec<u8>>,
}

impl Form<'_> {
    fn new(n: u32) -> Self {
        Form {
            id: id(n),
            category: "bug",
            description: "La carte reste blanche après la synchro".into(),
            logs: None,
            context: json!({"app_version": "1.4.2", "route": "/nests/:id", "platform": "android"})
                .to_string(),
            media: Vec::new(),
        }
    }
}

async fn send(app: &TestApp, user: &str, form: &Form<'_>) -> (StatusCode, HeaderMap, Value) {
    let mut fields = vec![
        ("id", form.id.as_str()),
        ("surface", "app"),
        ("category", form.category),
        ("description", form.description.as_str()),
        ("steps", "1. ouvrir la carte\n2. synchroniser"),
        ("context", form.context.as_str()),
    ];
    if let Some(l) = &form.logs {
        fields.push(("logs", l.as_str()));
    }
    let files: Vec<(&str, &[u8])> = form.media.iter().map(|m| ("media", m.as_slice())).collect();
    let (ct, body) = multipart(&fields, &files);
    let token = app.token(user);
    let (s, h, bytes) = app
        .send_raw(Method::POST, URL, Some(&token), Some((ct, body)))
        .await;
    (s, h, serde_json::from_slice(&bytes).unwrap_or(Value::Null))
}

fn all_text(fake: &Fake) -> String {
    fake.requests()
        .iter()
        .map(|r| format!("{} {} {}", r.path, r.authorization, r.body))
        .collect::<Vec<_>>()
        .join("\n")
}

#[tokio::test]
async fn creates_an_issue_with_media_sanitized_logs_and_no_identity() {
    let (app, fake) = app_with_fake().await;
    let mut form = Form::new(1);
    form.logs = Some(
        [
            "12:00:00.000 I GET /api/v1/nests/0190f2a4-1b2c-7d3e-8f40-123456789abc 200 31 ms",
            "12:00:01.000 W tap at 48.692140, 6.184320 by alice_test (Alice Fictive)",
            "12:00:02.000 E Authorization: Bearer eyJhbGciOiJIUzI1NiJ9.eyJzdWIiOiIxIn0.c2ln",
            "12:00:03.000 D body {\"farmer_phone\":\"0612345678\"}",
        ]
        .join("\n"),
    );
    form.context = json!({
        "app_version": "1.4.2",
        "route": "/nests/0190f2a4-1b2c-7d3e-8f40-123456789abc",
        "screen": "412x915@2.6",
        "evil": "drop",
    })
    .to_string();
    let gps_photo = insert_after_soi(PHOTO_420, &exif(1, b"SECRET-GPS"));
    form.media = vec![gps_photo, CLIP.to_vec()];
    let (s, _, v) = send(&app, ALICE, &form).await;
    assert_eq!(s, StatusCode::CREATED, "{v}");
    assert_eq!(v, json!({"reference": 1}));

    let files = fake.files();
    assert_eq!(files.len(), 2);
    assert!(files.iter().all(|f| f.method == Method::PUT));
    assert!(
        files[0].path.ends_with(&format!("/{}/1.jpg", id(1))),
        "{}",
        files[0].path
    );
    assert!(files[1].path.ends_with(&format!("/{}/2.mp4", id(1))));
    assert!(files[0].path.contains("/contents/media/20"));
    let jpeg = STANDARD
        .decode(files[0].body["content"].as_str().unwrap())
        .unwrap();
    assert!(jpeg.starts_with(&[0xFF, 0xD8]));
    assert!(!contains(&jpeg, b"Exif"));
    assert!(!contains(&jpeg, b"SECRET-GPS"));
    let mp4 = STANDARD
        .decode(files[1].body["content"].as_str().unwrap())
        .unwrap();
    assert_eq!(&mp4[4..8], b"ftyp");

    let issues = fake.issues();
    assert_eq!(issues.len(), 1);
    let issue = &issues[0];
    assert_eq!(issue.authorization, format!("Bearer {TOKEN}"));
    assert_eq!(issue.body["labels"], json!(["bug", "app"]));
    assert_eq!(
        issue.body["title"],
        "[app] Bug : La carte reste blanche après la synchro"
    );
    let body = issue.body["body"].as_str().unwrap();
    for section in [
        "## Description",
        "## Étapes pour reproduire",
        "## Contexte technique",
        "## Journal technique",
        "<details>",
        "## Médias",
    ] {
        assert!(body.contains(section), "missing {section} in {body}");
    }
    let keys = sauvbusard_server::auth::crypto::AccountKeys::from_base64(ACCOUNT_KEY).unwrap();
    let hash = &keys.hash_code("feedback-reporter", ALICE)[..12];
    assert!(body.contains(&format!("- Auteur : r-{hash}\n")), "{body}");
    assert!(body.contains("- route : `/nests/<id>`"), "{body}");
    assert!(body.contains("- screen : `412x915@2.6`"));
    assert!(!body.contains("evil"));
    assert!(
        body.contains("tap at <coord> by <pseudo> (<pseudo>)"),
        "{body}"
    );
    assert!(body.contains("Authorization: <secret>"));
    assert!(body.contains("D body <json>"));
    assert!(body.contains("![Image 1](https://github.com/SauvBusard/retours/blob/main/media/"));
    assert!(body.contains("?raw=true)"));
    assert!(body.contains("[Vidéo](https://github.com/SauvBusard/retours/blob/main/media/"));

    let everything = all_text(&fake);
    for leak in [
        "alice_test",
        "Alice Fictive",
        ALICE,
        "48.692140",
        "6.184320",
        "eyJhbGci",
        "0612345678",
        "SECRET-GPS",
    ] {
        assert!(!everything.contains(leak), "{leak} leaked to GitHub");
    }
    for r in fake.requests() {
        assert_eq!(r.authorization, format!("Bearer {TOKEN}"));
    }

    let row: (String, i64, String, String, String) = sqlx::query_as(
        "SELECT account_id, issue_number, issue_url, category, surface FROM feedback_reports WHERE id = ?",
    )
    .bind(id(1))
    .fetch_one(&app.state.pool)
    .await
    .unwrap();
    assert_eq!(
        row,
        (
            ALICE.to_string(),
            1,
            "https://github.com/SauvBusard/retours/issues/1".into(),
            "bug".into(),
            "app".into()
        )
    );
}

#[tokio::test]
async fn same_id_returns_the_same_reference_without_a_second_issue() {
    let (app, fake) = app_with_fake().await;
    let form = Form::new(2);
    let (s1, _, v1) = send(&app, ALICE, &form).await;
    let (s2, _, v2) = send(&app, ALICE, &form).await;
    assert_eq!((s1, s2), (StatusCode::CREATED, StatusCode::CREATED));
    assert_eq!(v1, v2);
    assert_eq!(fake.issues().len(), 1);
    let (s3, _, v3) = send(&app, BOB, &form).await;
    assert_eq!(s3, StatusCode::UNPROCESSABLE_ENTITY, "{v3}");
}

#[tokio::test]
async fn admin_gets_the_link_and_the_admin_list_names_the_reporter() {
    let (app, _fake) = app_with_fake().await;
    let mut form = Form::new(3);
    form.category = "idea";
    let (s, _, v) = send(&app, ALICE, &form).await;
    assert_eq!((s, v), (StatusCode::CREATED, json!({"reference": 1})));
    let mut form = Form::new(4);
    form.category = "question";
    let (s, _, v) = send(&app, ADMIN, &form).await;
    assert_eq!(s, StatusCode::CREATED);
    assert_eq!(
        v,
        json!({"reference": 2, "url": "https://github.com/SauvBusard/retours/issues/2"})
    );

    let (s, list) = app.get("/admin/feedback", ADMIN).await;
    assert_eq!(s, StatusCode::OK);
    let items = list["items"].as_array().unwrap();
    assert_eq!(items.len(), 2);
    let alice = items.iter().find(|i| i["reference"] == 1).unwrap();
    assert_eq!(alice["account"]["pseudonym"], "alice_test");
    assert_eq!(alice["category"], "idea");
    assert_eq!(
        app.get("/admin/feedback", ALICE).await.0,
        StatusCode::FORBIDDEN
    );
    let token = app.token_without_mfa(ADMIN);
    let (s, _, _) = app
        .send(Method::GET, "/api/v1/admin/feedback", Some(&token), None)
        .await;
    assert_eq!(s, StatusCode::FORBIDDEN);
}

#[tokio::test]
async fn retour_label_for_ideas_and_site_surface() {
    let (app, fake) = app_with_fake().await;
    let (ct, body) = multipart(
        &[
            ("id", &id(5)),
            ("surface", "site"),
            ("category", "idea"),
            ("description", "Un export PDF serait utile"),
            ("context", "{}"),
        ],
        &[],
    );
    let token = app.token(BOB);
    let (s, _, _) = app
        .send_raw(Method::POST, URL, Some(&token), Some((ct, body)))
        .await;
    assert_eq!(s, StatusCode::CREATED);
    let issue = &fake.issues()[0];
    assert_eq!(issue.body["labels"], json!(["retour", "site"]));
    assert_eq!(
        issue.body["title"],
        "[site] Idée : Un export PDF serait utile"
    );
    let text = issue.body["body"].as_str().unwrap();
    assert!(!text.contains("## Journal technique"));
    assert!(!text.contains("## Médias"));
    assert!(!text.contains("## Étapes pour reproduire"));
}

#[tokio::test]
async fn pending_accounts_may_report_but_not_anonymous_or_deleting_ones() {
    let (app, fake) = app_with_fake().await;
    let (s, v) = app.register("pending_one").await;
    assert_eq!(s, StatusCode::CREATED);
    let token = v["access_token"].as_str().unwrap().to_string();
    let user = v["user"]["id"].as_str().unwrap().to_string();
    let (ct, body) = multipart(
        &[
            ("id", &id(6)),
            ("surface", "app"),
            ("category", "bug"),
            ("description", "Je ne peux pas finir mon inscription"),
            ("context", "{}"),
        ],
        &[],
    );
    let (s, _, _) = app
        .send_raw(
            Method::POST,
            URL,
            Some(&token),
            Some((ct.clone(), body.clone())),
        )
        .await;
    assert_eq!(s, StatusCode::CREATED);
    assert!(!all_text(&fake).contains("pending_one"));
    let (s, _, _) = app
        .send_raw(Method::POST, URL, None, Some((ct.clone(), body.clone())))
        .await;
    assert_eq!(s, StatusCode::UNAUTHORIZED);
    sqlx::query("UPDATE users SET deletion_requested_at = '2026-01-01T00:00:00.000Z', deletion_due_at = '2099-01-01T00:00:00.000Z', deletion_mode = 'anonymise' WHERE id = ?")
        .bind(&user)
        .execute(&app.state.pool)
        .await
        .unwrap();
    let (s, _, v) = app
        .send_raw(Method::POST, URL, Some(&token), Some((ct, body)))
        .await;
    assert_eq!(s, StatusCode::FORBIDDEN, "{v:?}");
}

#[tokio::test]
async fn rate_limited_after_five_per_hour_and_twenty_per_day() {
    let (app, fake) = app_with_fake().await;
    for n in 0..5 {
        assert_eq!(
            send(&app, ALICE, &Form::new(100 + n)).await.0,
            StatusCode::CREATED
        );
    }
    let (s, h, v) = send(&app, ALICE, &Form::new(105)).await;
    assert_eq!(s, StatusCode::TOO_MANY_REQUESTS);
    assert_eq!(v["code"], "rate_limited");
    let wait: u64 = h["retry-after"].to_str().unwrap().parse().unwrap();
    assert!((1..=3601).contains(&wait), "{wait}");
    assert_eq!(fake.issues().len(), 5);
    assert_eq!(
        send(&app, BOB, &Form::new(106)).await.0,
        StatusCode::CREATED
    );

    sqlx::query("UPDATE feedback_reports SET created_at = '2000-01-01T00:00:00.000Z'")
        .execute(&app.state.pool)
        .await
        .unwrap();
    let now = app.state.clock.now();
    for n in 0..20 {
        sqlx::query("INSERT INTO feedback_reports (id, account_id, issue_number, issue_url, category, surface, created_at) VALUES (?, ?, 1, 'u', 'bug', 'app', ?)")
            .bind(id(200 + n))
            .bind(ALICE)
            .bind(sauvbusard_server::domain::time::fmt(now - Duration::hours(2) - Duration::minutes(i64::from(n))))
            .execute(&app.state.pool)
            .await
            .unwrap();
    }
    let (s, h, _) = send(&app, ALICE, &Form::new(300)).await;
    assert_eq!(s, StatusCode::TOO_MANY_REQUESTS);
    let wait: u64 = h["retry-after"].to_str().unwrap().parse().unwrap();
    assert!(wait > 3600 && wait <= 86_400, "{wait}");
}

#[tokio::test]
async fn unavailable_without_token_and_when_github_fails() {
    let app = TestApp::new().await;
    app.seed().await;
    let (s, _, v) = send(&app, ALICE, &Form::new(7)).await;
    assert_eq!(s, StatusCode::SERVICE_UNAVAILABLE);
    assert_eq!(v["code"], "feedback_unavailable");
    let (_, _, reference) = app.anon(Method::GET, "/reference", None).await;
    assert_eq!(reference["feedback_enabled"], false);

    let (app, fake) = app_with_fake().await;
    let (_, _, reference) = app.anon(Method::GET, "/reference", None).await;
    assert_eq!(reference["feedback_enabled"], true);
    fake.fail.store(1, Ordering::SeqCst);
    let (s, _, v) = send(&app, ALICE, &Form::new(8)).await;
    assert_eq!(s, StatusCode::SERVICE_UNAVAILABLE);
    assert_eq!(v["code"], "feedback_unavailable");
    assert!(!v.to_string().contains(TOKEN));
    assert_eq!(app.count("SELECT COUNT(*) FROM feedback_reports").await, 0);
    assert_eq!(
        send(&app, ALICE, &Form::new(8)).await.0,
        StatusCode::CREATED
    );
}

#[tokio::test]
async fn validation_and_size_limits() {
    let (app, fake) = app_with_fake().await;
    let mut form = Form::new(9);
    form.description = "   ".into();
    let (s, _, v) = send(&app, ALICE, &form).await;
    assert_eq!(s, StatusCode::UNPROCESSABLE_ENTITY);
    assert_eq!(v["errors"][0]["field"], "description");

    let mut form = Form::new(10);
    form.description = "é".repeat(5001);
    assert_eq!(
        send(&app, ALICE, &form).await.0,
        StatusCode::UNPROCESSABLE_ENTITY
    );
    form.description = "é".repeat(5000);
    assert_eq!(send(&app, ALICE, &form).await.0, StatusCode::CREATED);

    let mut form = Form::new(11);
    form.category = "rant";
    form.context = "[1]".into();
    let (s, _, v) = send(&app, ALICE, &form).await;
    assert_eq!(s, StatusCode::UNPROCESSABLE_ENTITY);
    let fields: Vec<&str> = v["errors"]
        .as_array()
        .unwrap()
        .iter()
        .map(|e| e["field"].as_str().unwrap())
        .collect();
    assert_eq!(fields, ["category", "context"]);

    let mut form = Form::new(12);
    form.media = vec![PHOTO_420.to_vec(); 4];
    let (s, _, v) = send(&app, ALICE, &form).await;
    assert_eq!(s, StatusCode::UNPROCESSABLE_ENTITY, "{v}");
    form.media = vec![CLIP.to_vec(), CLIP.to_vec()];
    assert_eq!(
        send(&app, ALICE, &form).await.0,
        StatusCode::UNPROCESSABLE_ENTITY
    );
    form.media = vec![b"GIF89a-not-allowed".to_vec()];
    let (s, _, v) = send(&app, ALICE, &form).await;
    assert_eq!(
        (s, v["code"].as_str()),
        (
            StatusCode::UNPROCESSABLE_ENTITY,
            Some("media_unsupported_format")
        )
    );
    form.media = vec![vec![0xFF; 1_600_000]];
    form.media[0][1] = 0xD8;
    let (s, _, v) = send(&app, ALICE, &form).await;
    assert_eq!(
        (s, v["code"].as_str()),
        (StatusCode::PAYLOAD_TOO_LARGE, Some("media_too_large"))
    );

    form.media = vec![vec![0u8; 23 * 1024 * 1024]];
    let (s, _, _) = send(&app, ALICE, &form).await;
    assert_eq!(s, StatusCode::PAYLOAD_TOO_LARGE);
    assert_eq!(fake.files().len(), 0);
    assert_eq!(fake.issues().len(), 1);
}

#[tokio::test]
async fn reports_follow_the_account_and_expire_after_a_year() {
    let (app, _fake) = app_with_fake().await;
    let (s, v) = app.register_active("leaving_one").await;
    assert_eq!(s, StatusCode::CREATED);
    let leaving = v["user"]["id"].as_str().unwrap().to_string();
    let token = v["access_token"].as_str().unwrap().to_string();
    let (ct, body) = multipart(
        &[
            ("id", &id(13)),
            ("surface", "app"),
            ("category", "bug"),
            ("description", "Bouton absent"),
            ("context", "{}"),
        ],
        &[],
    );
    let (s, _, _) = app
        .send_raw(Method::POST, URL, Some(&token), Some((ct, body)))
        .await;
    assert_eq!(s, StatusCode::CREATED);
    assert_eq!(send(&app, BOB, &Form::new(14)).await.0, StatusCode::CREATED);
    let (s, _, export) = app
        .send(Method::GET, "/api/v1/me/export", Some(&token), None)
        .await;
    assert_eq!(s, StatusCode::OK);
    assert_eq!(export["feedback_reports"].as_array().unwrap().len(), 1);
    assert_eq!(export["feedback_reports"][0]["reference"], 1);

    sqlx::query("DELETE FROM users WHERE id = ?")
        .bind(&leaving)
        .execute(&app.state.pool)
        .await
        .unwrap();
    assert_eq!(app.count("SELECT COUNT(*) FROM feedback_reports").await, 1);
    sqlx::query("UPDATE feedback_reports SET created_at = '2000-01-01T00:00:00.000Z'")
        .execute(&app.state.pool)
        .await
        .unwrap();
    let report = retention::purge(&app.state.pool, app.state.photos.as_ref())
        .await
        .unwrap();
    assert_eq!(report.feedback_reports, 1);
    assert_eq!(app.count("SELECT COUNT(*) FROM feedback_reports").await, 0);
}
