mod common;

use axum::http::{Method, StatusCode};
use common::*;
use serde_json::{Value, json};

const FIREFOX: &str = "Mozilla/5.0 (X11; Linux x86_64; rv:130.0) Gecko/20100101 Firefox/130.0";
const PIXEL: &str = "Mozilla/5.0 (Linux; Android 14; Pixel 8) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/128.0.0.0 Mobile Safari/537.36";

async fn login_as(app: &TestApp, pseudonym: &str, ua: &str) -> Value {
    let (s, _, v) = app
        .send_h(
            Method::POST,
            "/api/v1/auth/login",
            &[("user-agent", ua)],
            Some(json!({"login": pseudonym, "password": PASSWORD})),
        )
        .await;
    assert_eq!(s, StatusCode::OK, "{v}");
    v
}

async fn sessions(app: &TestApp, token: &str) -> Vec<Value> {
    let (s, _, v) = app.bearer(Method::GET, "/me/sessions", token, None).await;
    assert_eq!(s, StatusCode::OK, "{v}");
    v.as_array().unwrap().clone()
}

#[tokio::test]
async fn sessions_are_listed_with_a_device_family_and_revoked_one_by_one() {
    let app = TestApp::seeded().await;
    app.register_active("sess_zoe").await;
    let desktop = login_as(&app, "sess_zoe", FIREFOX).await;
    let phone = login_as(&app, "sess_zoe", PIXEL).await;
    let desktop_token = desktop["access_token"].as_str().unwrap();
    let phone_token = phone["access_token"].as_str().unwrap();

    let list = sessions(&app, desktop_token).await;
    assert_eq!(list.len(), 3);
    let current: Vec<&Value> = list.iter().filter(|s| s["current"] == true).collect();
    assert_eq!(current.len(), 1);
    assert_eq!(current[0]["device"], "Firefox sur Linux");
    let other = list
        .iter()
        .find(|s| s["device"] == "Chrome sur Android")
        .expect("phone session");
    assert_eq!(other["current"], false);
    assert_eq!(other["web"], false);
    assert!(other["created_at"].as_str().unwrap() <= other["last_used_at"].as_str().unwrap());
    assert!(!other.to_string().contains("127.0.0.1"));
    let legacy = list.iter().find(|s| s["device"].is_null());
    assert!(
        legacy.is_some(),
        "the registration session has no user agent"
    );

    let id = other["id"].as_str().unwrap();
    let (s, _, _) = app
        .bearer(
            Method::DELETE,
            &format!("/me/sessions/{id}"),
            desktop_token,
            None,
        )
        .await;
    assert_eq!(s, StatusCode::NO_CONTENT);
    let (s, _, _) = app.bearer(Method::GET, "/me", phone_token, None).await;
    assert_eq!(
        s,
        StatusCode::UNAUTHORIZED,
        "revoking kills the access token at once"
    );
    let (s, _, v) = app
        .anon(
            Method::POST,
            "/auth/refresh",
            Some(json!({"refresh_token": phone["refresh_token"]})),
        )
        .await;
    assert_eq!(s, StatusCode::UNAUTHORIZED, "{v}");
    let list = sessions(&app, desktop_token).await;
    assert_eq!(list.len(), 2);
    assert!(list.iter().all(|s| s["id"] != id));

    let (s, _, _) = app
        .bearer(
            Method::DELETE,
            &format!("/me/sessions/{id}"),
            desktop_token,
            None,
        )
        .await;
    assert_eq!(s, StatusCode::NOT_FOUND);
    let (s, _, _) = app
        .bearer(
            Method::DELETE,
            "/me/sessions/not-a-session",
            desktop_token,
            None,
        )
        .await;
    assert_eq!(s, StatusCode::NOT_FOUND);
}

#[tokio::test]
async fn a_session_of_another_account_cannot_be_listed_or_revoked() {
    let app = TestApp::seeded().await;
    app.register_active("sess_ana").await;
    app.register_active("sess_ben").await;
    let ana = login_as(&app, "sess_ana", FIREFOX).await;
    let ben = login_as(&app, "sess_ben", PIXEL).await;
    let ben_token = ben["access_token"].as_str().unwrap();
    let ben_list = sessions(&app, ben_token).await;
    let ben_current = ben_list.iter().find(|s| s["current"] == true).unwrap()["id"]
        .as_str()
        .unwrap()
        .to_string();
    let ana_token = ana["access_token"].as_str().unwrap();
    assert!(
        sessions(&app, ana_token)
            .await
            .iter()
            .all(|s| s["id"] != ben_current)
    );
    let (s, _, _) = app
        .bearer(
            Method::DELETE,
            &format!("/me/sessions/{ben_current}"),
            ana_token,
            None,
        )
        .await;
    assert_eq!(s, StatusCode::NOT_FOUND);
    let (s, _, _) = app.bearer(Method::GET, "/me", ben_token, None).await;
    assert_eq!(s, StatusCode::OK);
    let (s, _, _) = app.anon(Method::GET, "/me/sessions", None).await;
    assert_eq!(s, StatusCode::UNAUTHORIZED);
}

#[tokio::test]
async fn an_expired_session_is_not_listed() {
    let app = TestApp::seeded().await;
    app.register_active("sess_old").await;
    let v = login_as(&app, "sess_old", FIREFOX).await;
    let token = v["access_token"].as_str().unwrap();
    sqlx::query(
        "UPDATE refresh_tokens SET expires_at = '2000-01-01T00:00:00.000Z' WHERE device IS NULL",
    )
    .execute(&app.state.pool)
    .await
    .unwrap();
    assert_eq!(sessions(&app, token).await.len(), 1);
}
