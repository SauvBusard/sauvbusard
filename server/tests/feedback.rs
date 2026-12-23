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
    branch: Arc<AtomicUsize>,
}

impl Fake {
    fn requests(&self) -> Vec<Recorded> {
        self.log.lock().unwrap().clone()
    }
    fn issues(&self) -> Vec<Recorded> {
        self.requests()
            .into_iter()
            .filter(|r| r.path.ends_with("/issues") && r.method == Method::POST)
            .collect()
    }
    fn patches(&self) -> Vec<Recorded> {
        self.requests()
            .into_iter()
            .filter(|r| r.method == Method::PATCH)
            .collect()
    }
    fn files(&self) -> Vec<Recorded> {
        self.requests()
            .into_iter()
            .filter(|r| r.path.contains("/contents/"))
            .collect()
    }
    fn git(&self) -> Vec<String> {
        self.requests()
            .into_iter()
            .filter(|r| r.path.contains("/git/"))
            .map(|r| format!("{} {}", r.method, r.path))
            .collect()
    }
}

const REPO: &str = "/repos/SauvBusard/sauvbusard";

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
    let Some(rest) = path.strip_prefix(REPO) else {
        return (StatusCode::NOT_FOUND, axum::Json(json!({})));
    };
    match (method.clone(), rest) {
        (Method::GET, "/git/ref/heads/feedback-media") => {
            if fake.branch.load(Ordering::SeqCst) > 0 {
                (StatusCode::OK, axum::Json(json!({"object": {"sha": "c1"}})))
            } else {
                (
                    StatusCode::NOT_FOUND,
                    axum::Json(json!({"message": "Not Found"})),
                )
            }
        }
        (Method::POST, "/git/trees") => (StatusCode::CREATED, axum::Json(json!({"sha": "t1"}))),
        (Method::POST, "/git/commits") => (StatusCode::CREATED, axum::Json(json!({"sha": "c1"}))),
        (Method::POST, "/git/refs") => {
            fake.branch.store(1, Ordering::SeqCst);
            (
                StatusCode::CREATED,
                axum::Json(json!({"ref": "refs/heads/feedback-media"})),
            )
        }
        (Method::PUT, r) if r.starts_with("/contents/") => {
            (StatusCode::CREATED, axum::Json(json!({"content": {}})))
        }
        (Method::POST, "/issues") => {
            let n = fake.issues.fetch_add(1, Ordering::SeqCst) + 1;
            (
                StatusCode::CREATED,
                axum::Json(
                    json!({"number": n, "html_url": format!("https://github.com/SauvBusard/sauvbusard/issues/{n}")}),
                ),
            )
        }
        (Method::PATCH, r) if r.starts_with("/issues/") => (StatusCode::OK, axum::Json(json!({}))),
        _ => (
            StatusCode::NOT_FOUND,
            axum::Json(json!({"message": "Not Found"})),
        ),
    }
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
    surface: &'a str,
    category: &'a str,
    description: String,
    logs: Option<String>,
    context: String,
    screenshot: Option<Vec<u8>>,
    media: Vec<Vec<u8>>,
}

impl Form<'_> {
    fn new(n: u32) -> Self {
        Form {
            id: id(n),
            surface: "app",
            category: "bug",
            description: "La carte reste blanche après la synchro".into(),
            logs: None,
            context: json!({"app_version": "1.4.2", "route": "/nests/:id", "platform": "android"})
                .to_string(),
            screenshot: None,
            media: Vec::new(),
        }
    }
}

async fn send(app: &TestApp, user: &str, form: &Form<'_>) -> (StatusCode, HeaderMap, Value) {
    let mut fields = vec![
        ("id", form.id.as_str()),
        ("surface", form.surface),
        ("category", form.category),
        ("description", form.description.as_str()),
        ("steps", "1. ouvrir la carte\n2. synchroniser"),
        ("context", form.context.as_str()),
    ];
    if let Some(l) = &form.logs {
        fields.push(("logs", l.as_str()));
    }
    let mut files: Vec<(&str, &[u8])> = Vec::new();
    if let Some(shot) = &form.screenshot {
        files.push(("screenshot", shot.as_slice()));
    }
    files.extend(form.media.iter().map(|m| ("media", m.as_slice())));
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

const LEAKS: [&str; 14] = [
    "alice_test",
    "Alice Fictive",
    "bob_test",
    ALICE,
    "48.692140",
    "6.184320",
    "48°41",
    "26CP10175A",
    "54395",
    "eyJhbGci",
    "0612345678",
    "SECRET-GPS",
    "camille@example.test",
    "geo:48",
];

fn assert_no_leak(fake: &Fake) {
    let everything = all_text(fake);
    for leak in LEAKS {
        assert!(!everything.contains(leak), "{leak} leaked to GitHub");
    }
    for r in fake.requests() {
        assert_eq!(r.authorization, format!("Bearer {TOKEN}"));
    }
}

fn gps_photo() -> Vec<u8> {
    insert_after_soi(PHOTO_420, &exif(1, b"SECRET-GPS"))
}

async fn full_report(app: &TestApp) -> Value {
    let mut form = Form::new(1);
    form.description = "Le nid 26CP10175A de bob_test à 48.692140, 6.184320 (48°41'31\"N) commune 54395 a disparu ; écrire à camille@example.test ou geo:48.69,6.18".into();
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
    form.screenshot = Some(gps_photo());
    form.media = vec![gps_photo(), CLIP.to_vec()];
    let (s, _, v) = send(app, ALICE, &form).await;
    assert_eq!(s, StatusCode::CREATED, "{v}");
    v
}

#[tokio::test]
async fn publishes_a_sanitized_public_issue_and_keeps_attachments_private() {
    let (app, fake) = app_with_fake().await;
    let v = full_report(&app).await;
    assert_eq!(
        v,
        json!({"reference": 1, "url": "https://github.com/SauvBusard/sauvbusard/issues/1"})
    );

    assert_eq!(
        fake.git(),
        [
            "GET /repos/SauvBusard/sauvbusard/git/ref/heads/feedback-media",
            "POST /repos/SauvBusard/sauvbusard/git/trees",
            "POST /repos/SauvBusard/sauvbusard/git/commits",
            "POST /repos/SauvBusard/sauvbusard/git/refs",
        ]
    );
    let refs = fake
        .requests()
        .into_iter()
        .find(|r| r.path.ends_with("/git/refs"))
        .unwrap();
    assert_eq!(refs.body["ref"], "refs/heads/feedback-media");
    let commit = fake
        .requests()
        .into_iter()
        .find(|r| r.path.ends_with("/git/commits"))
        .unwrap();
    assert_eq!(commit.body["parents"], json!([]));

    let files = fake.files();
    assert_eq!(files.len(), 1, "only the masked screenshot is published");
    let shot = &files[0];
    assert_eq!(shot.method, Method::PUT);
    assert_eq!(shot.body["branch"], "feedback-media");
    assert!(
        shot.path
            .starts_with("/repos/SauvBusard/sauvbusard/contents/20")
    );
    assert!(
        shot.path.ends_with(&format!("/{}/1.jpg", id(1))),
        "{}",
        shot.path
    );
    let jpeg = STANDARD
        .decode(shot.body["content"].as_str().unwrap())
        .unwrap();
    assert!(jpeg.starts_with(&[0xFF, 0xD8]));
    assert!(!contains(&jpeg, b"Exif"));

    let issues = fake.issues();
    assert_eq!(issues.len(), 1);
    let issue = &issues[0];
    assert_eq!(issue.body["labels"], json!(["feedback", "bug", "app"]));
    let title = issue.body["title"].as_str().unwrap();
    assert!(
        title.starts_with("[app] Bug : Le nid <code> de <pseudo> à <coord>"),
        "{title}"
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
    assert!(body.contains(
        "![Capture d'écran masquée 1](https://github.com/SauvBusard/sauvbusard/raw/feedback-media/"
    ));
    assert!(body.contains("2 pièce(s) jointe(s) en attente de vérification."));
    assert_no_leak(&fake);

    let rows: Vec<(String, String, Option<String>, Option<String>)> = sqlx::query_as(
        "SELECT kind, status, storage_key, public_url FROM feedback_media WHERE feedback_id = ? ORDER BY position",
    )
    .bind(id(1))
    .fetch_all(&app.state.pool)
    .await
    .unwrap();
    assert_eq!(rows.len(), 3);
    assert_eq!(
        (rows[0].0.as_str(), rows[0].1.as_str()),
        ("screenshot", "approved")
    );
    assert!(rows[0].2.is_none() && rows[0].3.is_some());
    for (row, kind) in rows[1..].iter().zip(["photo", "video"]) {
        assert_eq!((row.0.as_str(), row.1.as_str()), (kind, "pending"));
        let key = row.2.as_deref().unwrap();
        let stored = app.state.photos.get(key).await.unwrap().unwrap();
        assert!(!contains(&stored, b"SECRET-GPS"));
        assert!(row.3.is_none());
    }
}

#[tokio::test]
async fn preview_shows_the_exact_public_text() {
    let (app, fake) = app_with_fake().await;
    let token = app.token(ALICE);
    let input = json!({
        "surface": "app",
        "category": "bug",
        "description": "Le nid 26CP10175A de bob_test à 48.692140, 6.184320 a disparu",
        "steps": "1. ouvrir la carte\n2. synchroniser",
        "context": {"app_version": "1.4.2", "route": "/nests/:id", "platform": "android"},
        "screenshot": false,
        "attachments": 1,
    });
    let (s, _, preview) = app
        .send(
            Method::POST,
            "/api/v1/feedback/preview",
            Some(&token),
            Some(input),
        )
        .await;
    assert_eq!(s, StatusCode::OK, "{preview}");
    assert_eq!(preview["labels"], json!(["feedback", "bug", "app"]));
    assert!(fake.requests().is_empty());
    let mut form = Form::new(2);
    form.description = "Le nid 26CP10175A de bob_test à 48.692140, 6.184320 a disparu".into();
    form.media = vec![PHOTO_420.to_vec()];
    assert_eq!(send(&app, ALICE, &form).await.0, StatusCode::CREATED);
    let issue = &fake.issues()[0];
    assert_eq!(issue.body["title"], preview["title"]);
    assert_eq!(issue.body["body"], preview["body"]);
    assert!(
        preview["body"]
            .as_str()
            .unwrap()
            .contains("Le nid <code> de <pseudo> à <coord> a disparu")
    );
    let (s, _, _) = app
        .send(
            Method::POST,
            "/api/v1/feedback/preview",
            None,
            Some(json!({})),
        )
        .await;
    assert_eq!(s, StatusCode::UNAUTHORIZED);
}

#[tokio::test]
async fn admin_approves_or_rejects_pending_attachments() {
    let (app, fake) = app_with_fake().await;
    full_report(&app).await;
    let before = fake.requests().len();
    assert_eq!(app.get("/me", ADMIN).await.1["pending_feedback_media"], 2);
    assert_eq!(
        app.get("/me", ALICE).await.1["pending_feedback_media"],
        Value::Null
    );

    assert_eq!(
        app.get("/admin/feedback/media", ALICE).await.0,
        StatusCode::FORBIDDEN
    );
    let (s, list) = app.get("/admin/feedback/media", ADMIN).await;
    assert_eq!(s, StatusCode::OK);
    let items = list["items"].as_array().unwrap();
    assert_eq!(items.len(), 2);
    assert_eq!(items[0]["kind"], "photo");
    assert_eq!(items[0]["reference"], 1);
    assert_eq!(items[0]["account"]["pseudonym"], "alice_test");
    let photo = items[0]["id"].as_str().unwrap().to_string();
    let video = items[1]["id"].as_str().unwrap().to_string();

    let admin = app.token(ADMIN);
    let (s, h, bytes) = app
        .send_raw(
            Method::GET,
            &format!("/api/v1/admin/feedback/media/{photo}"),
            Some(&admin),
            None,
        )
        .await;
    assert_eq!(s, StatusCode::OK);
    assert_eq!(h["content-type"], "image/jpeg");
    assert_eq!(h["cache-control"], "no-store");
    assert!(bytes.starts_with(&[0xFF, 0xD8]));
    assert_eq!(
        fake.requests().len(),
        before,
        "nothing published before approval"
    );

    let user = app.token(ALICE);
    let (s, _, _) = app
        .send(
            Method::POST,
            &format!("/api/v1/admin/feedback/media/{photo}/approve"),
            Some(&user),
            None,
        )
        .await;
    assert_eq!(s, StatusCode::FORBIDDEN);
    let (s, _, v) = app
        .send(
            Method::POST,
            &format!("/api/v1/admin/feedback/media/{photo}/approve"),
            Some(&admin),
            None,
        )
        .await;
    assert_eq!(s, StatusCode::OK, "{v}");
    assert_eq!(v["status"], "approved");
    let public = v["public_url"].as_str().unwrap();
    assert!(public.starts_with("https://github.com/SauvBusard/sauvbusard/raw/feedback-media/20"));
    assert!(public.ends_with(&format!("/{}/2.jpg", id(1))));
    let files = fake.files();
    assert_eq!(files.len(), 2);
    assert_eq!(files[1].body["branch"], "feedback-media");
    let jpeg = STANDARD
        .decode(files[1].body["content"].as_str().unwrap())
        .unwrap();
    assert!(!contains(&jpeg, b"Exif"));
    assert_eq!(fake.git().len(), 5, "the existing branch is only checked");
    let patch = fake.patches();
    assert_eq!(patch.len(), 1);
    assert_eq!(patch[0].path, "/repos/SauvBusard/sauvbusard/issues/1");
    let body = patch[0].body["body"].as_str().unwrap();
    assert!(body.contains(&format!("![Image 2]({public})")), "{body}");
    assert!(body.contains("1 pièce(s) jointe(s) en attente de vérification."));

    let (s, _, _) = app
        .send(
            Method::POST,
            &format!("/api/v1/admin/feedback/media/{photo}/approve"),
            Some(&admin),
            None,
        )
        .await;
    assert_eq!(s, StatusCode::NOT_FOUND);

    let key: String = sqlx::query_scalar("SELECT storage_key FROM feedback_media WHERE id = ?")
        .bind(&video)
        .fetch_one(&app.state.pool)
        .await
        .unwrap();
    let (s, _, v) = app
        .send(
            Method::POST,
            &format!("/api/v1/admin/feedback/media/{video}/reject"),
            Some(&admin),
            None,
        )
        .await;
    assert_eq!(
        (s, v["status"].as_str()),
        (StatusCode::OK, Some("rejected"))
    );
    assert!(app.state.photos.get(&key).await.unwrap().is_none());
    assert_eq!(fake.files().len(), 2, "a rejected file is never published");
    let last = fake.patches().pop().unwrap();
    let body = last.body["body"].as_str().unwrap();
    assert!(!body.contains("en attente"));
    assert!(!body.contains(".mp4"));
    assert_eq!(
        app.get("/admin/feedback/media", ADMIN).await.1["items"],
        json!([])
    );
    assert_eq!(app.get("/me", ADMIN).await.1["pending_feedback_media"], 0);
    assert_no_leak(&fake);
}

#[tokio::test]
async fn unapproved_attachments_expire_after_thirty_days() {
    let (app, _fake) = app_with_fake().await;
    full_report(&app).await;
    let keys: Vec<String> =
        sqlx::query_scalar("SELECT storage_key FROM feedback_media WHERE status = 'pending'")
            .fetch_all(&app.state.pool)
            .await
            .unwrap();
    assert_eq!(keys.len(), 2);
    let report = retention::purge(&app.state.pool, app.state.photos.as_ref())
        .await
        .unwrap();
    assert_eq!(report.feedback_media, 0);
    sqlx::query("UPDATE feedback_media SET created_at = '2000-01-01T00:00:00.000Z'")
        .execute(&app.state.pool)
        .await
        .unwrap();
    app.state
        .photos
        .put(
            "private/feedback-media/orphan.jpg",
            Bytes::from_static(b"x"),
        )
        .await
        .unwrap();
    let later = app.state.clock.now() + Duration::hours(2);
    let report = retention::purge_at(&app.state.pool, app.state.photos.as_ref(), later)
        .await
        .unwrap();
    assert_eq!(report.feedback_media, 3);
    for key in keys
        .iter()
        .map(String::as_str)
        .chain(["private/feedback-media/orphan.jpg"])
    {
        assert!(app.state.photos.get(key).await.unwrap().is_none(), "{key}");
    }
    assert_eq!(
        app.count("SELECT COUNT(*) FROM feedback_media WHERE status = 'expired'")
            .await,
        2
    );
}

#[tokio::test]
async fn screenshots_are_accepted_from_the_app_only() {
    let (app, fake) = app_with_fake().await;
    let mut form = Form::new(3);
    form.surface = "site";
    form.screenshot = Some(PHOTO_420.to_vec());
    let (s, _, v) = send(&app, ALICE, &form).await;
    assert_eq!(s, StatusCode::UNPROCESSABLE_ENTITY, "{v}");
    assert_eq!(v["errors"][0]["field"], "screenshot");
    assert!(fake.requests().is_empty());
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
    assert_eq!(
        (s, v),
        (
            StatusCode::CREATED,
            json!({"reference": 1, "url": "https://github.com/SauvBusard/sauvbusard/issues/1"})
        )
    );
    let mut form = Form::new(4);
    form.category = "question";
    let (s, _, v) = send(&app, ADMIN, &form).await;
    assert_eq!(s, StatusCode::CREATED);
    assert_eq!(
        v,
        json!({"reference": 2, "url": "https://github.com/SauvBusard/sauvbusard/issues/2"})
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
async fn enhancement_label_for_ideas_and_site_surface() {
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
    assert_eq!(
        issue.body["labels"],
        json!(["feedback", "enhancement", "site"])
    );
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
        sqlx::query("INSERT INTO feedback_reports (id, account_id, issue_number, issue_url, issue_body, category, surface, created_at) VALUES (?, ?, 1, 'u', 'b', 'bug', 'app', ?)")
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

#[tokio::test]
async fn migration_0017_chains_from_the_previous_migration() {
    let migrator = sqlx::migrate!("./migrations");
    let previous = migrator
        .iter()
        .map(|m| m.version)
        .filter(|v| *v < 17)
        .max()
        .expect("a migration before 0017");
    let dir = tempfile::tempdir().expect("tempdir");
    let pool = sauvbusard_server::db::connect(&format!("sqlite://{}/old.db", dir.path().display()))
        .await
        .expect("db");
    migrator
        .run_to(previous, &pool)
        .await
        .expect("migrate to previous");
    sqlx::query("INSERT INTO users (id, pseudonym, password_hash, role, status, created_at, updated_at, last_seen_at) VALUES ('u-old', 'ancien', 'x', 'observer', 'active', '2026-01-01T00:00:00.000Z', '2026-01-01T00:00:00.000Z', '2026-01-01T00:00:00.000Z')")
        .execute(&pool)
        .await
        .expect("user");
    sauvbusard_server::db::migrate(&pool)
        .await
        .expect("migrate to latest");
    sqlx::query("INSERT INTO feedback_reports (id, account_id, issue_number, issue_url, issue_body, category, surface, created_at) VALUES ('f1', 'u-old', 1, 'u', 'b', 'bug', 'app', '2026-03-01T00:00:00.000Z')")
        .execute(&pool)
        .await
        .expect("report");
    sqlx::query("INSERT INTO feedback_media (id, feedback_id, position, kind, status, storage_key, bytes, created_at) VALUES ('m1', 'f1', 1, 'photo', 'pending', 'k', 1, '2026-03-01T00:00:00.000Z')")
        .execute(&pool)
        .await
        .expect("media");
    let bad = sqlx::query("INSERT INTO feedback_media (id, feedback_id, position, kind, status, bytes, created_at) VALUES ('m2', 'f1', 2, 'photo', 'published', 1, '2026-03-01T00:00:00.000Z')")
        .execute(&pool)
        .await;
    assert!(bad.is_err());
    sqlx::query("DELETE FROM users WHERE id = 'u-old'")
        .execute(&pool)
        .await
        .expect("delete");
    let left: i64 = sqlx::query_scalar("SELECT COUNT(*) FROM feedback_media")
        .fetch_one(&pool)
        .await
        .unwrap();
    assert_eq!(left, 0);
}
