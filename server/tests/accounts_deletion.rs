mod common;

use axum::http::{Method, StatusCode};
use chrono::{Duration, Utc};
use common::*;
use sauvbusard_server::domain::time;
use sauvbusard_server::retention;
use serde_json::{Value, json};

async fn purge(app: &TestApp) -> retention::Report {
    retention::purge_at(
        &app.state.pool,
        app.state.photos.as_ref(),
        app.state.clock.now(),
    )
    .await
    .unwrap()
}

async fn request_deletion(app: &TestApp, user: &str, mode: &str) -> (StatusCode, Value) {
    let (s, _, v) = app
        .bearer(
            Method::DELETE,
            "/me",
            &app.token(user),
            Some(json!({"password": PASSWORD, "observations": mode})),
        )
        .await;
    (s, v)
}

async fn count(app: &TestApp, sql: &str) -> i64 {
    sqlx::query_scalar(sqlx::AssertSqlSafe(sql.to_string()))
        .fetch_one(&app.state.pool)
        .await
        .unwrap()
}

#[tokio::test]
async fn deletion_has_a_grace_period_that_limits_the_session() {
    let app = TestApp::seeded().await;
    let (_, _, login) = app.login("alice_test", PASSWORD).await;
    let refresh = login["refresh_token"].as_str().unwrap().to_string();
    let (s, v) = request_deletion(&app, ALICE, "anonymise").await;
    assert_eq!(s, StatusCode::ACCEPTED);
    assert_eq!(v["mode"], "anonymise");
    let due = time::parse(v["deletion_due_at"].as_str().unwrap()).unwrap();
    let expected = app.state.clock.now() + Duration::days(28);
    assert!((due - expected).num_seconds().abs() < 5);

    let (s, _, _) = app
        .anon(
            Method::POST,
            "/auth/refresh",
            Some(json!({"refresh_token": refresh})),
        )
        .await;
    assert_eq!(s, StatusCode::UNAUTHORIZED);
    let (s, _, v) = app.login("alice_test", PASSWORD).await;
    assert_eq!(s, StatusCode::OK);
    assert!(v["user"]["deletion_due_at"].is_string());
    let t = v["access_token"].as_str().unwrap().to_string();
    let (s, _, me) = app.bearer(Method::GET, "/me", &t, None).await;
    assert_eq!(s, StatusCode::OK);
    assert!(me["deletion_due_at"].is_string());
    for (method, path) in [
        (Method::GET, "/observations"),
        (Method::GET, "/sync/pull"),
        (Method::GET, "/me/consents"),
        (Method::GET, "/me/export"),
        (Method::PATCH, "/me"),
    ] {
        let (s, _, v) = app.bearer(method, path, &t, Some(json!({}))).await;
        assert_eq!(
            (s, v["code"].as_str()),
            (StatusCode::FORBIDDEN, Some("account_deletion_pending")),
            "{path}"
        );
    }
    let (_, o) = app.get(&format!("/observations/{OBS_PLAIN}"), BOB).await;
    assert_eq!(o["author_pseudonym"], Value::Null);
    let (s, _) = app.get(&format!("/users/{ALICE}"), BOB).await;
    assert_eq!(s, StatusCode::NOT_FOUND);

    let (s, _, v) = app
        .bearer(Method::POST, "/me/deletion/cancel", &t, None)
        .await;
    assert_eq!(s, StatusCode::OK);
    assert_eq!(v["deletion_due_at"], Value::Null);
    let (s, _) = app.get(&format!("/users/{ALICE}"), BOB).await;
    assert_eq!(s, StatusCode::OK);
    let (s, _, _) = app
        .bearer(Method::POST, "/me/deletion/cancel", &t, None)
        .await;
    assert_eq!(s, StatusCode::NOT_FOUND);
    let (s, _, _) = app
        .bearer(
            Method::POST,
            "/me/deletion/confirm",
            &t,
            Some(json!({"password": PASSWORD})),
        )
        .await;
    assert_eq!(s, StatusCode::NOT_FOUND);
    let kinds: Vec<String> = sqlx::query_scalar(
        "SELECT kind FROM account_events WHERE user_id = ? AND kind LIKE 'deletion_%' ORDER BY rowid",
    )
    .bind(ALICE)
    .fetch_all(&app.state.pool)
    .await
    .unwrap();
    assert_eq!(kinds, ["deletion_requested", "deletion_cancelled"]);
}

#[tokio::test]
async fn delete_mode_trashes_content_at_once_and_cancel_restores_only_that() {
    let app = TestApp::seeded().await;
    let earlier = time::fmt(Utc::now() - Duration::days(3));
    app.delete(&format!("/observations/{OBS_PLAIN}"), ALICE)
        .await;
    sqlx::query("UPDATE observations SET deleted_at = ? WHERE id = ?")
        .bind(&earlier)
        .bind(OBS_PLAIN)
        .execute(&app.state.pool)
        .await
        .unwrap();
    let (s, _) = request_deletion(&app, ALICE, "delete").await;
    assert_eq!(s, StatusCode::ACCEPTED);
    let (s, _) = app
        .get(&format!("/observations/{OBS_SENSITIVE}"), BOB)
        .await;
    assert_eq!(s, StatusCode::NOT_FOUND);
    let (s, _) = app.get(&format!("/nests/{NEST}"), COORD).await;
    assert_eq!(s, StatusCode::NOT_FOUND);

    let (_, _, login) = app.login("alice_test", PASSWORD).await;
    let t = login["access_token"].as_str().unwrap();
    app.bearer(Method::POST, "/me/deletion/cancel", t, None)
        .await;
    let (s, _) = app
        .get(&format!("/observations/{OBS_SENSITIVE}"), BOB)
        .await;
    assert_eq!(s, StatusCode::OK);
    let (s, _) = app.get(&format!("/nests/{NEST}"), COORD).await;
    assert_eq!(s, StatusCode::OK);
    let (s, _) = app.get(&format!("/observations/{OBS_PLAIN}"), BOB).await;
    assert_eq!(s, StatusCode::NOT_FOUND);
    let stamp: Option<String> =
        sqlx::query_scalar("SELECT deleted_at FROM observations WHERE id = ?")
            .bind(OBS_PLAIN)
            .fetch_one(&app.state.pool)
            .await
            .unwrap();
    assert_eq!(stamp, Some(earlier));
}

#[tokio::test]
async fn purge_erases_due_accounts_with_their_mode() {
    let app = TestApp::seeded().await;
    let (s, _) = request_deletion(&app, ALICE, "anonymise").await;
    assert_eq!(s, StatusCode::ACCEPTED);
    app.state.clock.advance(Duration::days(27));
    assert_eq!(purge(&app).await.due_deletions, 0);
    assert_eq!(
        count(
            &app,
            "SELECT COUNT(*) FROM users WHERE pseudonym = 'alice_test'"
        )
        .await,
        1
    );
    app.state.clock.advance(Duration::days(2));
    assert_eq!(purge(&app).await.due_deletions, 1);
    assert_eq!(
        count(
            &app,
            "SELECT COUNT(*) FROM users WHERE pseudonym = 'alice_test'"
        )
        .await,
        0
    );
    let (s, o) = app.get(&format!("/observations/{OBS_PLAIN}"), BOB).await;
    assert_eq!(s, StatusCode::OK);
    assert_eq!(o["author_id"], Value::Null);
    assert_eq!(
        count(
            &app,
            "SELECT COUNT(*) FROM consents WHERE user_id = '01900000-0000-7000-8000-000000000003'"
        )
        .await,
        0
    );
    assert_eq!(count(&app, "SELECT COUNT(*) FROM recovery_codes WHERE user_id = '01900000-0000-7000-8000-000000000003'").await, 0);

    let app = TestApp::seeded().await;
    request_deletion(&app, ALICE, "delete").await;
    app.state.clock.advance(Duration::days(29));
    assert_eq!(purge(&app).await.due_deletions, 1);
    assert_eq!(
        count(
            &app,
            "SELECT COUNT(*) FROM observations WHERE author_id IS NULL"
        )
        .await,
        0
    );
    assert_eq!(count(&app, "SELECT COUNT(*) FROM nests").await, 0);
}

#[tokio::test]
async fn confirm_erases_now_with_the_requested_mode_and_needs_the_password() {
    let app = TestApp::seeded().await;
    request_deletion(&app, BOB, "delete").await;
    let (_, _, login) = app.login("bob_test", PASSWORD).await;
    let t = login["access_token"].as_str().unwrap();
    let (s, _, v) = app
        .bearer(
            Method::POST,
            "/me/deletion/confirm",
            t,
            Some(json!({"password": "wrong-password-1"})),
        )
        .await;
    assert_eq!(
        (s, v["code"].as_str()),
        (StatusCode::UNAUTHORIZED, Some("invalid_credentials"))
    );
    let (s, _, _) = app
        .bearer(
            Method::POST,
            "/me/deletion/confirm",
            t,
            Some(json!({"password": PASSWORD})),
        )
        .await;
    assert_eq!(s, StatusCode::NO_CONTENT);
    assert_eq!(
        count(
            &app,
            "SELECT COUNT(*) FROM users WHERE pseudonym = 'bob_test'"
        )
        .await,
        0
    );
    assert_eq!(
        count(
            &app,
            "SELECT COUNT(*) FROM observations WHERE id = '01900000-0000-7000-8000-000000000211'"
        )
        .await,
        0
    );
}

#[tokio::test]
async fn deletion_with_2fa_needs_a_code_and_the_last_admin_stays() {
    let app = TestApp::seeded().await;
    let t = app.token(ADMIN);
    let (s, _, v) = app
        .bearer(
            Method::DELETE,
            "/me",
            &t,
            Some(json!({"password": PASSWORD, "observations": "anonymise"})),
        )
        .await;
    assert_eq!(
        (s, v["code"].as_str()),
        (StatusCode::UNAUTHORIZED, Some("mfa_invalid"))
    );
    let (s, _, v) = app
        .bearer(
            Method::DELETE,
            "/me",
            &t,
            Some(json!({"password": PASSWORD, "code": app.totp(TOTP_SECRET, 0), "observations": "anonymise"})),
        )
        .await;
    assert_eq!(
        (s, v["code"].as_str()),
        (StatusCode::UNPROCESSABLE_ENTITY, Some("validation"))
    );
    assert_eq!(
        count(
            &app,
            "SELECT COUNT(*) FROM users WHERE id = '01900000-0000-7000-8000-000000000001'"
        )
        .await,
        1
    );
}

#[tokio::test]
async fn pending_account_can_delete_itself() {
    let app = TestApp::seeded().await;
    let (_, reg) = app.register("partant_test").await;
    let t = reg["access_token"].as_str().unwrap();
    let (s, _, _) = app
        .bearer(
            Method::DELETE,
            "/me",
            t,
            Some(json!({"password": PASSWORD, "observations": "anonymise", "immediate": true})),
        )
        .await;
    assert_eq!(s, StatusCode::NO_CONTENT);
    assert_eq!(
        count(
            &app,
            "SELECT COUNT(*) FROM users WHERE pseudonym = 'partant_test'"
        )
        .await,
        0
    );
}

#[tokio::test]
async fn stale_pending_and_old_rejected_accounts_are_purged() {
    let app = TestApp::seeded().await;
    app.register("vieux_test").await;
    app.register("recent_test").await;
    let (_, rejected) = app.register("refuse_test").await;
    let rid = rejected["user"]["id"].as_str().unwrap();
    app.set_status(rid, "rejected").await;
    sqlx::query("UPDATE users SET status_changed_at = ? WHERE id = ?")
        .bind(app.state.clock.stamp())
        .bind(rid)
        .execute(&app.state.pool)
        .await
        .unwrap();
    assert_eq!(purge(&app).await.pending_accounts, 0);
    app.state.clock.advance(Duration::days(29));
    app.register("tardif_test").await;
    assert_eq!(
        count(
            &app,
            "SELECT COUNT(*) FROM users WHERE status IN ('pending', 'rejected')"
        )
        .await,
        4
    );
    app.state.clock.advance(Duration::days(2));
    let report = purge(&app).await;
    assert_eq!((report.pending_accounts, report.rejected_accounts), (2, 1));
    assert_eq!(
        count(
            &app,
            "SELECT COUNT(*) FROM users WHERE status IN ('pending', 'rejected')"
        )
        .await,
        1
    );
}
