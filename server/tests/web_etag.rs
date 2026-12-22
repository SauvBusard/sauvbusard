mod common;

use axum::http::{Method, StatusCode, header};
use common::*;
use serde_json::{Value, json};

const VISIT: &str = "01900000-0000-7000-8000-000000000401";
const CHICK: &str = "01900000-0000-7000-8000-000000000501";

struct Reply {
    status: StatusCode,
    etag: Option<String>,
    body: Value,
}

async fn call(
    app: &TestApp,
    method: Method,
    path: &str,
    user: &str,
    if_match: Option<&str>,
    body: Option<Value>,
) -> Reply {
    let token = format!("Bearer {}", app.token(user));
    let mut headers = vec![("authorization", token.as_str())];
    if let Some(m) = if_match {
        headers.push(("if-match", m));
    }
    let (status, h, body) = app
        .send_h(method, &format!("/api/v1{path}"), &headers, body)
        .await;
    Reply {
        status,
        etag: h.get(header::ETAG).map(|v| v.to_str().unwrap().to_string()),
        body,
    }
}

async fn fetch(app: &TestApp, path: &str, user: &str) -> Reply {
    call(app, Method::GET, path, user, None, None).await
}

fn plain(updated_at: &str, notes: &str) -> Value {
    let mut o = obs(OBS_PLAIN, updated_at);
    o["notes"] = json!(notes);
    o["lat"] = json!(48.70123);
    o["lon"] = json!(6.20456);
    o
}

#[tokio::test]
async fn item_gets_carry_the_updated_at_as_etag() {
    let app = TestApp::seeded().await;
    let o = fetch(&app, &format!("/observations/{OBS_PLAIN}"), ALICE).await;
    assert_eq!(o.status, StatusCode::OK);
    assert_eq!(
        o.etag,
        Some(format!("\"{}\"", o.body["updated_at"].as_str().unwrap()))
    );
    let n = fetch(&app, &format!("/nests/{NEST}"), ALICE).await;
    assert_eq!(
        n.etag,
        Some(format!("\"{}\"", n.body["updated_at"].as_str().unwrap()))
    );
    let stranger = fetch(&app, &format!("/observations/{OBS_SENSITIVE}"), BOB).await;
    let author = fetch(&app, &format!("/observations/{OBS_SENSITIVE}"), ALICE).await;
    assert_eq!(stranger.etag, author.etag);
    assert_eq!(
        fetch(&app, &format!("/nests/{NEST}"), BOB).await.etag,
        n.etag
    );
    assert!(fetch(&app, "/observations", ALICE).await.etag.is_none());
}

#[tokio::test]
async fn if_match_applies_once_then_answers_412_with_the_server_record() {
    let app = TestApp::seeded().await;
    let path = format!("/observations/{OBS_PLAIN}");
    let first = fetch(&app, &path, ALICE).await;
    let etag = first.etag.clone().unwrap();

    let ok = call(
        &app,
        Method::PUT,
        &path,
        ALICE,
        Some(&etag),
        Some(plain("2000-01-01T00:00:00Z", "edited")),
    )
    .await;
    assert_eq!(ok.status, StatusCode::OK, "{}", ok.body);
    assert_eq!(ok.body["notes"], "edited");
    let new_version = ok.body["updated_at"].as_str().unwrap().to_string();
    assert!(new_version.as_str() > first.body["updated_at"].as_str().unwrap());
    assert!(new_version.as_str() > "2026-06");
    assert_eq!(ok.etag, Some(format!("\"{new_version}\"")));

    let stale = call(
        &app,
        Method::PUT,
        &path,
        ALICE,
        Some(&etag),
        Some(plain("2030-01-01T00:00:00Z", "lost")),
    )
    .await;
    assert_eq!(stale.status, StatusCode::PRECONDITION_FAILED);
    assert_eq!(stale.body["code"], "stale");
    assert_eq!(stale.body["server_record"]["notes"], "edited");
    assert_eq!(stale.body["server_record"]["updated_at"], new_version);
    assert_eq!(fetch(&app, &path, ALICE).await.body["notes"], "edited");

    let retry = call(
        &app,
        Method::PUT,
        &path,
        ALICE,
        ok.etag.as_deref(),
        Some(plain("1999-01-01T00:00:00Z", "again")),
    )
    .await;
    assert_eq!(retry.status, StatusCode::OK);
    assert_eq!(retry.body["notes"], "again");
    assert!(retry.body["updated_at"].as_str().unwrap() > new_version.as_str());

    let any = call(
        &app,
        Method::PUT,
        &path,
        ALICE,
        Some("*"),
        Some(plain("1999-01-01T00:00:00Z", "wildcard")),
    )
    .await;
    assert_eq!(any.status, StatusCode::OK);
    assert_eq!(any.body["notes"], "wildcard");
    let bare = call(
        &app,
        Method::PUT,
        &path,
        ALICE,
        Some(&new_version),
        Some(plain("1999-01-01T00:00:00Z", "bare")),
    )
    .await;
    assert_eq!(bare.status, StatusCode::PRECONDITION_FAILED);
    let weak = fetch(&app, &path, ALICE).await;
    let w = format!("W/{}", weak.etag.unwrap());
    assert_eq!(
        call(
            &app,
            Method::PUT,
            &path,
            ALICE,
            Some(&w),
            Some(plain("1999-01-01T00:00:00Z", "weak"))
        )
        .await
        .status,
        StatusCode::OK
    );
}

#[tokio::test]
async fn the_server_fixes_updated_at_even_when_the_body_has_none_or_one_in_the_future() {
    let app = TestApp::seeded().await;
    let path = format!("/observations/{OBS_PLAIN}");
    let etag = fetch(&app, &path, ALICE).await.etag.unwrap();
    let mut body = plain("2026-01-01T00:00:00Z", "no stamp");
    body.as_object_mut().unwrap().remove("updated_at");
    let r = call(&app, Method::PUT, &path, ALICE, Some(&etag), Some(body)).await;
    assert_eq!(r.status, StatusCode::OK, "{}", r.body);
    let stamped = r.body["updated_at"].as_str().unwrap().to_string();
    let r = call(
        &app,
        Method::PUT,
        &path,
        ALICE,
        r.etag.as_deref(),
        Some(plain("2099-01-01T00:00:00Z", "future")),
    )
    .await;
    assert_eq!(r.status, StatusCode::OK);
    let later = r.body["updated_at"].as_str().unwrap();
    assert!(later > stamped.as_str() && later < "2090");
    let bad = call(
        &app,
        Method::PUT,
        &path,
        ALICE,
        Some("not-a-version"),
        Some(plain("2026-01-01T00:00:00Z", "x")),
    )
    .await;
    assert_eq!(
        (bad.status, bad.body["code"].as_str()),
        (StatusCode::UNPROCESSABLE_ENTITY, Some("validation"))
    );
}

#[tokio::test]
async fn without_if_match_the_mobile_last_write_wins_rule_is_unchanged() {
    let app = TestApp::seeded().await;
    let path = format!("/observations/{OBS_PLAIN}");
    let old = call(
        &app,
        Method::PUT,
        &path,
        ALICE,
        None,
        Some(plain("2026-05-14T07:50:00Z", "old")),
    )
    .await;
    assert_eq!(
        (old.status, old.body["code"].as_str()),
        (StatusCode::CONFLICT, Some("stale"))
    );
    assert!(old.body["server_record"].is_object());
    let newer = call(
        &app,
        Method::PUT,
        &path,
        ALICE,
        None,
        Some(plain("2026-07-01T00:00:00Z", "new")),
    )
    .await;
    assert_eq!(newer.status, StatusCode::OK);
    assert_eq!(newer.body["updated_at"], "2026-07-01T00:00:00.000Z");
    let nest_path = format!("/nests/{NEST}");
    let mut stale_nest = nest(NEST, "2026-01-01T00:00:00Z");
    stale_nest["status"] = json!("located");
    let n = call(&app, Method::PUT, &nest_path, ALICE, None, Some(stale_nest)).await;
    assert_eq!(n.status, StatusCode::CONFLICT);
}

#[tokio::test]
async fn nests_visits_and_chicks_honour_if_match() {
    let app = TestApp::seeded().await;
    let path = format!("/nests/{NEST}");
    let etag = fetch(&app, &path, ALICE).await.etag.unwrap();
    let mut edited = nest(NEST, "2000-01-01T00:00:00Z");
    edited["status"] = json!("located");
    edited["remarks"] = json!("via web");
    let ok = call(
        &app,
        Method::PUT,
        &path,
        ALICE,
        Some(&etag),
        Some(edited.clone()),
    )
    .await;
    assert_eq!(ok.status, StatusCode::OK, "{}", ok.body);
    assert_eq!(ok.body["remarks"], "via web");
    let stale = call(&app, Method::PUT, &path, ALICE, Some(&etag), Some(edited)).await;
    assert_eq!(stale.status, StatusCode::PRECONDITION_FAILED);
    assert_eq!(stale.body["server_record"]["remarks"], "via web");

    let (_, detail) = app.get(&path, ALICE).await;
    let visit = detail["visits"][0].clone();
    assert_eq!(visit["id"], VISIT);
    let mut v = json!({"id": VISIT, "nest_id": NEST, "created_at": visit["created_at"], "updated_at": "2000-01-01T00:00:00Z", "visited_at": visit["visited_at"], "eggs_seen": 3, "chicks_seen": 1, "notes": "revue"});
    let version = format!("\"{}\"", visit["updated_at"].as_str().unwrap());
    let r = call(
        &app,
        Method::PUT,
        &format!("/nest-visits/{VISIT}"),
        ALICE,
        Some(&version),
        Some(v.clone()),
    )
    .await;
    assert_eq!(r.status, StatusCode::OK, "{}", r.body);
    assert_eq!(r.body["eggs_seen"], 3);
    v["eggs_seen"] = json!(9);
    let r = call(
        &app,
        Method::PUT,
        &format!("/nest-visits/{VISIT}"),
        ALICE,
        Some(&version),
        Some(v),
    )
    .await;
    assert_eq!(
        (r.status, r.body["server_record"]["eggs_seen"].as_i64()),
        (StatusCode::PRECONDITION_FAILED, Some(3))
    );

    let chick = detail["chicks"][0].clone();
    let c = json!({"id": CHICK, "nest_id": NEST, "created_at": chick["created_at"], "updated_at": "2000-01-01T00:00:00Z", "sex": "female", "wing_mm": 98, "weight_g": 130, "ringed_on": "2026-06-20"});
    let version = format!("\"{}\"", chick["updated_at"].as_str().unwrap());
    let r = call(
        &app,
        Method::PUT,
        &format!("/nest-chicks/{CHICK}"),
        ALICE,
        Some(&version),
        Some(c.clone()),
    )
    .await;
    assert_eq!(r.status, StatusCode::OK, "{}", r.body);
    let r = call(
        &app,
        Method::PUT,
        &format!("/nest-chicks/{CHICK}"),
        ALICE,
        Some(&version),
        Some(c),
    )
    .await;
    assert_eq!(r.status, StatusCode::PRECONDITION_FAILED);
}

#[tokio::test]
async fn a_precondition_never_tells_a_stranger_anything_about_the_record() {
    let app = TestApp::seeded().await;
    let path = format!("/observations/{OBS_SENSITIVE}");
    let etag = fetch(&app, &path, BOB).await.etag.unwrap();
    for header in [
        Some(etag.as_str()),
        Some("\"2000-01-01T00:00:00.000Z\""),
        Some("*"),
        None,
    ] {
        let r = call(
            &app,
            Method::PUT,
            &path,
            BOB,
            header,
            Some(obs(OBS_SENSITIVE, "2030-01-01T00:00:00Z")),
        )
        .await;
        assert_eq!(r.status, StatusCode::FORBIDDEN, "{header:?}");
        assert!(r.body.get("server_record").is_none());
        assert!(r.etag.is_none());
    }
    let nest_path = format!("/nests/{NEST}");
    for header in [Some("\"2000-01-01T00:00:00.000Z\""), Some("*")] {
        let r = call(
            &app,
            Method::PUT,
            &nest_path,
            BOB,
            header,
            Some(nest(NEST, "2030-01-01T00:00:00Z")),
        )
        .await;
        assert_eq!(r.status, StatusCode::FORBIDDEN);
        assert!(!r.body.to_string().contains("agriculteur"));
        assert!(!r.body.to_string().contains("Lieu-dit"));
        let visit = call(&app, Method::PUT, &format!("/nest-visits/{VISIT}"), BOB, header, Some(json!({"id": VISIT, "nest_id": NEST, "created_at": "2026-05-20T08:00:00Z", "updated_at": "2030-01-01T00:00:00Z", "visited_at": "2026-05-20T08:00:00Z"}))).await;
        assert_eq!(visit.status, StatusCode::FORBIDDEN);
        assert!(visit.body.get("server_record").is_none());
    }
    let missing = uid(7777);
    let r = call(
        &app,
        Method::PUT,
        &format!("/observations/{missing}"),
        BOB,
        Some("*"),
        Some(obs(&missing, "2030-01-01T00:00:00Z")),
    )
    .await;
    assert_eq!(r.status, StatusCode::NOT_FOUND);
    assert_eq!(
        app.delete(&format!("/observations/{OBS_PLAIN}"), ALICE)
            .await,
        StatusCode::NO_CONTENT
    );
    let trashed = fetch(&app, &format!("/observations/{OBS_PLAIN}"), BOB).await;
    let unknown = fetch(&app, &format!("/observations/{missing}"), BOB).await;
    assert_eq!(
        (trashed.status, trashed.etag.clone()),
        (StatusCode::NOT_FOUND, None)
    );
    assert_eq!(
        (unknown.status, unknown.etag),
        (StatusCode::NOT_FOUND, None)
    );
    assert_eq!(trashed.body, unknown.body);
}

#[tokio::test]
async fn a_hidden_record_exposes_the_same_etag_as_a_visible_one() {
    let app = TestApp::seeded().await;
    let path = format!("/observations/{OBS_BOB}");
    let before = fetch(&app, &path, ALICE).await;
    for (n, u) in [(1, ALICE), (2, COORD), (3, ADMIN)] {
        assert_eq!(
            app.report_from(u, n, "observation", OBS_BOB).await.0,
            StatusCode::CREATED
        );
    }
    let hidden = fetch(&app, &path, ALICE).await;
    let author = fetch(&app, &path, BOB).await;
    assert_eq!(hidden.body["under_review"], true);
    assert_eq!(hidden.etag, before.etag);
    assert_eq!(author.etag, before.etag);
}

#[tokio::test]
async fn cors_allows_if_match_and_exposes_etag() {
    let app = TestApp::with_args(&["--cors-origins", "https://web.example.test"]).await;
    app.seed().await;
    let (status, headers, _) = app
        .send_h(
            Method::OPTIONS,
            &format!("/api/v1/observations/{OBS_PLAIN}"),
            &[
                ("origin", "https://web.example.test"),
                ("access-control-request-method", "PUT"),
                (
                    "access-control-request-headers",
                    "authorization,if-match,content-type",
                ),
            ],
            None,
        )
        .await;
    assert!(status.is_success(), "{status}");
    let allowed = headers
        .get(header::ACCESS_CONTROL_ALLOW_HEADERS)
        .unwrap()
        .to_str()
        .unwrap()
        .to_lowercase();
    assert!(allowed.contains("if-match"), "{allowed}");
    let token = app.token(ALICE);
    let (_, headers, _) = app
        .send_h(
            Method::GET,
            &format!("/api/v1/observations/{OBS_PLAIN}"),
            &[
                ("origin", "https://web.example.test"),
                ("authorization", &format!("Bearer {token}")),
            ],
            None,
        )
        .await;
    let exposed = headers
        .get(header::ACCESS_CONTROL_EXPOSE_HEADERS)
        .unwrap()
        .to_str()
        .unwrap()
        .to_lowercase();
    assert!(exposed.contains("etag"), "{exposed}");
}

#[tokio::test]
async fn a_412_names_the_last_editor_unless_the_caller_blocked_them() {
    let app = TestApp::seeded().await;
    let path = format!("/nests/{NEST}");
    let etag = fetch(&app, &path, ALICE).await.etag.unwrap();
    let mut edit = fetch(&app, &path, COORD).await.body;
    edit["remarks"] = json!("coord edit");
    let ok = call(
        &app,
        Method::PUT,
        &path,
        COORD,
        Some(&etag),
        Some(edit.clone()),
    )
    .await;
    assert_eq!(ok.status, StatusCode::OK, "{}", ok.body);
    let version = ok.body["updated_at"].as_str().unwrap().to_string();

    edit["remarks"] = json!("lost");
    let stale = call(
        &app,
        Method::PUT,
        &path,
        ALICE,
        Some(&etag),
        Some(edit.clone()),
    )
    .await;
    assert_eq!(stale.status, StatusCode::PRECONDITION_FAILED);
    assert_eq!(stale.body["updated_at"], version);
    assert_eq!(stale.body["updated_by_pseudonym"], "coord_test");

    let (s, _) = app
        .put(&format!("/me/blocks/{COORD}"), ALICE, json!({}))
        .await;
    assert_eq!(s, StatusCode::OK);
    let hidden = call(&app, Method::PUT, &path, ALICE, Some(&etag), Some(edit)).await;
    assert_eq!(hidden.status, StatusCode::PRECONDITION_FAILED);
    assert_eq!(hidden.body["updated_at"], version);
    assert_eq!(hidden.body["updated_by_pseudonym"], Value::Null);
}
