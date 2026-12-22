mod common;

use axum::http::{Method, StatusCode};
use base64::Engine;
use base64::engine::general_purpose::URL_SAFE_NO_PAD;
use bytes::Bytes;
use chrono::{Duration, Utc};
use common::{ALICE, BOB, OBS_PLAIN, OBS_SENSITIVE, TestApp, obs, uid};
use sauvbusard_server::domain::time;
use sauvbusard_server::photos::{full_key, thumb_key};
use sauvbusard_server::retention::{self, Report};

fn ago(days: i64) -> String {
    time::fmt(Utc::now() - Duration::days(days))
}

async fn count(app: &TestApp, sql: &str) -> i64 {
    sqlx::query_scalar(sqlx::AssertSqlSafe(sql.to_string()))
        .fetch_one(&app.state.pool)
        .await
        .expect("count")
}

async fn purge(app: &TestApp) -> Report {
    retention::purge(&app.state.pool, app.state.photos.as_ref())
        .await
        .expect("purge")
}

#[tokio::test]
async fn soft_deleted_rows_are_removed_after_90_days_and_old_cursors_expire() {
    let app = TestApp::seeded().await;
    let token = app.token(ALICE);
    let (status, _, first) = app
        .send(Method::GET, "/api/v1/sync/pull", Some(&token), None)
        .await;
    assert_eq!(status, StatusCode::OK);
    let old_cursor = first["next_cursor"].as_str().expect("cursor").to_string();

    assert_eq!(
        app.delete(&format!("/observations/{OBS_SENSITIVE}"), ALICE)
            .await,
        StatusCode::NO_CONTENT
    );
    assert_eq!(
        app.delete(&format!("/observations/{OBS_PLAIN}"), ALICE)
            .await,
        StatusCode::NO_CONTENT
    );
    sqlx::query("UPDATE observations SET deleted_at = ? WHERE id = ?")
        .bind(ago(91))
        .bind(OBS_SENSITIVE)
        .execute(&app.state.pool)
        .await
        .expect("backdate");
    sqlx::query("UPDATE observations SET deleted_at = ? WHERE id = ?")
        .bind(ago(10))
        .bind(OBS_PLAIN)
        .execute(&app.state.pool)
        .await
        .expect("backdate");

    let photo = uid(970);
    sqlx::query("INSERT INTO photos (id, observation_id, author_id, width, height, bytes, created_at) VALUES (?, ?, ?, 10, 10, 10, ?)")
        .bind(&photo)
        .bind(OBS_SENSITIVE)
        .bind(ALICE)
        .bind(ago(100))
        .execute(&app.state.pool)
        .await
        .expect("photo");
    app.state
        .photos
        .put(&full_key(&photo), Bytes::from_static(b"x"))
        .await
        .expect("put");
    app.state
        .photos
        .put(&thumb_key(&photo), Bytes::from_static(b"x"))
        .await
        .expect("put");

    let report = purge(&app).await;
    assert_eq!(report.observations, 1);
    assert_eq!(report.photos, 1);
    assert_eq!(
        count(
            &app,
            "SELECT COUNT(*) FROM observations WHERE id = '01900000-0000-7000-8000-000000000201'"
        )
        .await,
        0
    );
    assert_eq!(
        count(
            &app,
            "SELECT COUNT(*) FROM observations WHERE id = '01900000-0000-7000-8000-000000000202'"
        )
        .await,
        1
    );
    assert_eq!(count(&app, "SELECT COUNT(*) FROM photos").await, 0);
    assert!(
        app.state
            .photos
            .get(&full_key(&photo))
            .await
            .expect("get")
            .is_none()
    );
    assert!(
        app.state
            .photos
            .get(&thumb_key(&photo))
            .await
            .expect("get")
            .is_none()
    );

    let purged: i64 = count(&app, "SELECT purged_through_seq FROM sync_purge").await;
    assert!(purged > 0);
    let (status, _, body) = app
        .send(
            Method::GET,
            &format!("/api/v1/sync/pull?cursor={old_cursor}"),
            Some(&token),
            None,
        )
        .await;
    assert_eq!(status, StatusCode::GONE);
    assert_eq!(body["code"], "cursor_expired");

    let (status, _, fresh) = app
        .send(Method::GET, "/api/v1/sync/pull", Some(&token), None)
        .await;
    assert_eq!(status, StatusCode::OK);
    let next = fresh["next_cursor"].as_str().expect("cursor");
    let (status, _, _) = app
        .send(
            Method::GET,
            &format!("/api/v1/sync/pull?cursor={next}"),
            Some(&token),
            None,
        )
        .await;
    assert_eq!(status, StatusCode::OK);

    let again = purge(&app).await;
    assert_eq!(again, Report::default());
    assert_eq!(
        count(&app, "SELECT purged_through_seq FROM sync_purge").await,
        purged
    );
}

#[tokio::test]
async fn purged_cursor_boundary_is_the_highest_removed_seq() {
    let app = TestApp::seeded().await;
    assert_eq!(
        app.delete(&format!("/observations/{OBS_PLAIN}"), ALICE)
            .await,
        StatusCode::NO_CONTENT
    );
    let seq: i64 = count(
        &app,
        &format!("SELECT seq FROM observations WHERE id = '{OBS_PLAIN}'"),
    )
    .await;
    sqlx::query("UPDATE observations SET deleted_at = ? WHERE id = ?")
        .bind(ago(120))
        .bind(OBS_PLAIN)
        .execute(&app.state.pool)
        .await
        .expect("backdate");
    purge(&app).await;
    assert_eq!(
        count(&app, "SELECT purged_through_seq FROM sync_purge").await,
        seq
    );
    let token = app.token(ALICE);
    let at = |c: i64| URL_SAFE_NO_PAD.encode(c.to_string());
    let (status, _, _) = app
        .send(
            Method::GET,
            &format!("/api/v1/sync/pull?cursor={}", at(seq - 1)),
            Some(&token),
            None,
        )
        .await;
    assert_eq!(status, StatusCode::GONE);
    let (status, _, _) = app
        .send(
            Method::GET,
            &format!("/api/v1/sync/pull?cursor={}", at(seq)),
            Some(&token),
            None,
        )
        .await;
    assert_eq!(status, StatusCode::OK);
}

#[tokio::test]
async fn inactive_accounts_are_deleted_and_their_data_anonymised() {
    let app = TestApp::seeded().await;
    sqlx::query("UPDATE users SET last_seen_at = ? WHERE id = ?")
        .bind(ago(3 * 365 + 5))
        .bind(ALICE)
        .execute(&app.state.pool)
        .await
        .expect("backdate");
    sqlx::query("UPDATE users SET last_seen_at = ? WHERE id = ?")
        .bind(ago(3 * 365 - 5))
        .bind(BOB)
        .execute(&app.state.pool)
        .await
        .expect("recent");
    let report = purge(&app).await;
    assert_eq!(report.accounts, 1);
    assert_eq!(
        count(
            &app,
            &format!("SELECT COUNT(*) FROM users WHERE id = '{ALICE}'")
        )
        .await,
        0
    );
    assert_eq!(
        count(
            &app,
            &format!("SELECT COUNT(*) FROM users WHERE id = '{BOB}'")
        )
        .await,
        1
    );
    assert_eq!(
        count(
            &app,
            "SELECT COUNT(*) FROM observations WHERE author_id IS NULL"
        )
        .await,
        3
    );
    assert_eq!(count(&app, "SELECT COUNT(*) FROM observations").await, 6);
    assert_eq!(
        count(&app, "SELECT COUNT(*) FROM nests WHERE author_id IS NULL").await,
        1
    );
}

#[tokio::test]
async fn refresh_tokens_and_audit_entries_expire() {
    let app = TestApp::seeded().await;
    let insert = |hash: &'static str, expires: String, revoked: Option<String>| {
        sqlx::query("INSERT INTO refresh_tokens (token_hash, user_id, family_id, issued_at, expires_at, revoked_at) VALUES (?, ?, 'f', ?, ?, ?)")
            .bind(hash)
            .bind(ALICE)
            .bind(ago(200))
            .bind(expires)
            .bind(revoked)
    };
    for q in [
        insert("expired-long-ago", ago(31), None),
        insert("revoked-long-ago", ago(-10), Some(ago(31))),
        insert("expired-recently", ago(29), None),
        insert("revoked-recently", ago(-10), Some(ago(2))),
        insert("valid", ago(-10), None),
    ] {
        q.execute(&app.state.pool).await.expect("token");
    }
    for (day, id) in [(ago(366), "old"), (ago(364), "recent")] {
        sqlx::query("INSERT INTO access_audit (actor_id, actor_pseudonym, entity_type, entity_id, day, first_at) VALUES (?, 'x', 'export', ?, ?, ?)")
            .bind(common::ADMIN)
            .bind(id)
            .bind(&day[..10])
            .bind(&day)
            .execute(&app.state.pool)
            .await
            .expect("audit");
    }
    let report = purge(&app).await;
    assert_eq!(report.refresh_tokens, 2);
    assert_eq!(report.audit, 1);
    assert_eq!(count(&app, "SELECT COUNT(*) FROM refresh_tokens").await, 3);
    assert_eq!(
        count(
            &app,
            "SELECT COUNT(*) FROM access_audit WHERE entity_id = 'recent'"
        )
        .await,
        1
    );
}

#[tokio::test]
async fn personal_tokens_expire_30_days_after_expiry_or_revocation() {
    let app = TestApp::seeded().await;
    for (id, expires, revoked) in [
        ("expired-long-ago", ago(31), None),
        ("revoked-long-ago", ago(-10), Some(ago(31))),
        ("expired-recently", ago(29), None),
        ("revoked-recently", ago(-10), Some(ago(2))),
        ("valid", ago(-10), None),
    ] {
        sqlx::query("INSERT INTO personal_tokens (id, account_id, name, token_hash, created_at, expires_at, revoked_at) VALUES (?1, ?2, 'script', ?1, ?3, ?4, ?5)")
            .bind(id)
            .bind(ALICE)
            .bind(ago(200))
            .bind(expires)
            .bind(revoked)
            .execute(&app.state.pool)
            .await
            .expect("token");
    }
    let report = purge(&app).await;
    assert_eq!(report.personal_tokens, 2);
    assert_eq!(count(&app, "SELECT COUNT(*) FROM personal_tokens").await, 3);
}

#[tokio::test]
async fn nests_visits_and_chicks_are_purged_with_their_photos() {
    let app = TestApp::seeded().await;
    let nest = common::NEST;
    assert_eq!(
        app.delete(&format!("/nests/{nest}"), ALICE).await,
        StatusCode::NO_CONTENT
    );
    let (status, _) = app
        .post(
            "/observations",
            ALICE,
            obs(&uid(980), "2026-06-01T00:00:00.000Z"),
        )
        .await;
    assert_eq!(status, StatusCode::CREATED);
    sqlx::query("UPDATE nests SET deleted_at = ? WHERE id = ?")
        .bind(ago(95))
        .bind(nest)
        .execute(&app.state.pool)
        .await
        .expect("backdate");
    let report = purge(&app).await;
    assert_eq!(report.nests, 1);
    assert_eq!(count(&app, "SELECT COUNT(*) FROM nests").await, 0);
    assert_eq!(count(&app, "SELECT COUNT(*) FROM nest_visits").await, 0);
    assert_eq!(count(&app, "SELECT COUNT(*) FROM nest_chicks").await, 0);
    assert_eq!(
        count(&app, "SELECT COUNT(*) FROM nest_farmer_contacts").await,
        0
    );
    assert!(count(&app, "SELECT COUNT(*) FROM observations").await >= 7);
}
