mod common;

use axum::http::{Method, StatusCode, header};
use common::*;
use sauvbusard_server::auth::token;
use sauvbusard_server::db;
use serde_json::{Value, json};

const ORIGIN: &str = "https://bird.example.test";
const WEB: [(&str, &str); 2] = [("origin", ORIGIN), ("x-requested-with", "sauvbusard")];

async fn app() -> TestApp {
    let app = TestApp::with_args(&[
        "--cors-origins",
        ORIGIN,
        "--snapshot-salt",
        "grades-test-salt-grades-test-salt",
    ])
    .await;
    app.seed().await;
    app
}

async fn member(app: &TestApp, n: u32, role: &str, mfa: bool) -> String {
    let id = uid(91000 + n);
    sqlx::query("INSERT INTO users (id, pseudonym, password_hash, role, status, created_at, updated_at, last_seen_at, totp_secret, totp_enabled_at) SELECT ?, ?, password_hash, ?, 'active', created_at, updated_at, last_seen_at, ?, ? FROM users WHERE id = ?")
        .bind(&id)
        .bind(format!("grade_{n}"))
        .bind(role)
        .bind(mfa.then_some("secret"))
        .bind(mfa.then_some("2026-01-01T00:00:00.000Z"))
        .bind(ALICE)
        .execute(&app.state.pool)
        .await
        .expect("member");
    sqlx::query("INSERT INTO terms_acceptances (user_id, terms_version, accepted_at) SELECT ?, terms_version, accepted_at FROM terms_acceptances WHERE user_id = ?")
        .bind(&id)
        .bind(ALICE)
        .execute(&app.state.pool)
        .await
        .expect("terms");
    id
}

fn bearer(id: &str, mfa: bool) -> String {
    token::issue_access(SECRET.as_bytes(), id, "", mfa, "", 900).expect("token")
}

async fn call(
    app: &TestApp,
    method: Method,
    path: &str,
    id: &str,
    mfa: bool,
) -> (StatusCode, Value) {
    let body = match (method.clone(), path) {
        (Method::POST, "/api/v1/me/tokens") => Some(json!({"name": "jeton", "password": PASSWORD})),
        (Method::POST | Method::PUT, _) => Some(json!({})),
        _ => None,
    };
    let (s, _, v) = app.send(method, path, Some(&bearer(id, mfa)), body).await;
    (s, v)
}

fn refused(s: StatusCode, v: &Value, grade: &str) {
    assert_eq!(s, StatusCode::FORBIDDEN, "{v}");
    assert_eq!(v["code"], "grade_insufficient", "{v}");
    assert_eq!(v["required_grade"], grade, "{v}");
}

fn not_refused(s: StatusCode, v: &Value) {
    assert!(
        !(s == StatusCode::FORBIDDEN && v["code"] == "grade_insufficient"),
        "{s} {v}"
    );
}

#[tokio::test]
async fn migration_0023_maps_roles_and_keeps_sectors() {
    let dir = tempfile::tempdir().expect("tempdir");
    let pool = db::connect(&format!("sqlite://{}/old.db", dir.path().display()))
        .await
        .expect("db");
    sqlx::migrate!("./migrations")
        .run_to(15, &pool)
        .await
        .expect("migrate to 0015");
    for (id, role, status) in [
        ("u-admin", "admin", "active"),
        ("u-obs", "observer", "active"),
        ("u-pending", "observer", "pending"),
        ("u-coord", "coordinator", "active"),
    ] {
        sqlx::query("INSERT INTO users (id, pseudonym, password_hash, role, status, created_at, updated_at, last_seen_at, membership_card_state) VALUES (?1, ?1, 'x', ?2, ?3, 't', 't', 't', 'verified')")
            .bind(id)
            .bind(role)
            .bind(status)
            .execute(&pool)
            .await
            .expect("user");
    }
    sqlx::query("INSERT INTO sectors (id, name, geometry, min_lon, min_lat, max_lon, max_lat, created_at, updated_at) VALUES ('s1', 'Nord', '{}', 0, 0, 1, 1, 't', 't')")
        .execute(&pool)
        .await
        .expect("sector");
    sqlx::query("INSERT INTO sector_coordinators (sector_id, user_id) VALUES ('s1', 'u-coord')")
        .execute(&pool)
        .await
        .expect("coordinator");
    sqlx::query("INSERT INTO personal_tokens (id, account_id, name, token_hash, created_at, expires_at) VALUES ('t1', 'u-obs', 'jeton', 'h', 't', 't')")
        .execute(&pool)
        .await
        .expect("token");
    sqlx::migrate!("./migrations")
        .run_to(22, &pool)
        .await
        .expect("migrate to 0022");
    sqlx::query("UPDATE users SET national_volunteer_id = '9002', staff = 1, home_commune_name = 'Commune Fictive' WHERE id = 'u-coord'")
        .execute(&pool)
        .await
        .expect("volunteer id");

    db::migrate(&pool).await.expect("migrate to latest");

    let users: Vec<(String, String, String, String)> =
        sqlx::query_as("SELECT id, role, status, membership_card_state FROM users ORDER BY id")
            .fetch_all(&pool)
            .await
            .expect("users");
    let roles: Vec<(&str, &str, &str)> = users
        .iter()
        .map(|u| (u.0.as_str(), u.1.as_str(), u.2.as_str()))
        .collect();
    assert_eq!(
        roles,
        vec![
            ("u-admin", "admin", "active"),
            ("u-coord", "confirmed_observer", "active"),
            ("u-obs", "confirmed_observer", "active"),
            ("u-pending", "confirmed_observer", "pending"),
        ]
    );
    assert!(users.iter().all(|u| u.3 == "verified"));
    let kept_columns: (Option<String>, i64, Option<String>) = sqlx::query_as(
        "SELECT national_volunteer_id, staff, home_commune_name FROM users WHERE id = 'u-coord'",
    )
    .fetch_one(&pool)
    .await
    .expect("kept columns");
    assert_eq!(
        kept_columns,
        (Some("9002".into()), 1, Some("Commune Fictive".into()))
    );
    let kept: i64 = sqlx::query_scalar(
        "SELECT COUNT(*) FROM sector_coordinators WHERE user_id = 'u-coord' AND sector_id = 's1'",
    )
    .fetch_one(&pool)
    .await
    .expect("sectors");
    assert_eq!(kept, 1);
    let tokens: i64 = sqlx::query_scalar("SELECT COUNT(*) FROM personal_tokens")
        .fetch_one(&pool)
        .await
        .expect("tokens");
    assert_eq!(tokens, 1);
    let violations: Vec<(String, i64, String, i64)> = sqlx::query_as("PRAGMA foreign_key_check")
        .fetch_all(&pool)
        .await
        .expect("fk check");
    assert!(violations.is_empty(), "{violations:?}");
    let refused = sqlx::query("UPDATE users SET role = 'coordinator' WHERE id = 'u-obs'")
        .execute(&pool)
        .await;
    assert!(refused.is_err());
}

#[tokio::test]
async fn each_grade_reaches_only_its_routes() {
    let app = app().await;
    let observer = member(&app, 1, "observer", false).await;
    let confirmed = member(&app, 2, "confirmed_observer", false).await;
    let manager = member(&app, 3, "data_manager", false).await;
    let basic = [
        (Method::GET, "/api/v1/search?q=nid"),
        (Method::GET, "/api/v1/media"),
        (Method::GET, "/api/v1/me/views"),
        (Method::POST, "/api/v1/batch"),
        (Method::GET, "/snapshot/manifest.json"),
    ];
    let national = [
        "/api/v1/exports/observations.csv",
        "/api/v1/exports/observations.geojson",
        "/api/v1/exports/nests.csv",
    ];
    let everyone = [
        "/api/v1/stats/summary",
        "/api/v1/sectors",
        "/api/v1/observations",
        "/api/v1/nests",
        "/api/v1/me/trash",
        "/api/v1/me/tokens",
        "/api/v1/sync/pull",
    ];
    for (method, path) in &basic {
        let (s, v) = call(&app, method.clone(), path, &observer, false).await;
        refused(s, &v, "confirmed_observer");
        for id in [&confirmed, &manager] {
            let (s, v) = call(&app, method.clone(), path, id, false).await;
            not_refused(s, &v);
        }
    }
    for id in [&observer, &confirmed] {
        let (s, v) = call(&app, Method::POST, "/api/v1/me/tokens", id, false).await;
        refused(s, &v, "data_manager");
    }
    let (s, v) = call(&app, Method::POST, "/api/v1/me/tokens", &manager, false).await;
    assert_eq!(s, StatusCode::CREATED, "{v}");
    for (id, expect) in [
        (&observer, StatusCode::FORBIDDEN),
        (&confirmed, StatusCode::FORBIDDEN),
        (&manager, StatusCode::OK),
    ] {
        let (s, v) = call(&app, Method::GET, "/api/v1/stats/field-days", id, false).await;
        assert_eq!(s, expect, "{v}");
    }
    for path in national {
        for id in [&observer, &confirmed] {
            let (s, v) = call(&app, Method::GET, path, id, false).await;
            refused(s, &v, "data_manager");
        }
        let (s, v) = call(&app, Method::GET, path, &manager, false).await;
        not_refused(s, &v);
        assert_ne!(s, StatusCode::FORBIDDEN, "{path} {v}");
    }
    for path in everyone {
        for id in [&observer, &confirmed, &manager] {
            let (s, v) = call(&app, Method::GET, path, id, false).await;
            assert_eq!(s, StatusCode::OK, "{path} {v}");
        }
    }
    for (method, path) in [
        (Method::GET, "/api/v1/admin/users"),
        (Method::GET, "/api/v1/admin/audit"),
        (Method::GET, "/api/v1/admin/reports"),
        (Method::GET, "/api/v1/admin/summary"),
        (Method::POST, "/api/v1/admin/snapshot/refresh"),
    ] {
        let (s, v) = call(&app, method, path, &manager, true).await;
        assert_eq!(s, StatusCode::FORBIDDEN, "{path} {v}");
    }
}

#[tokio::test]
async fn personal_tokens_read_the_snapshot_only_for_data_managers() {
    let app = app().await;
    let observer = member(&app, 4, "observer", false).await;
    let confirmed = member(&app, 5, "confirmed_observer", false).await;
    let manager = member(&app, 6, "data_manager", false).await;
    for (id, expect) in [(&manager, true), (&confirmed, false), (&observer, false)] {
        let secret = sauvbusard_server::auth::pat::new_secret();
        sqlx::query("INSERT INTO personal_tokens (id, account_id, name, token_hash, created_at, expires_at) VALUES (?, ?, 'jeton', ?, '2026-01-01T00:00:00.000Z', '2099-01-01T00:00:00.000Z')")
            .bind(uuid::Uuid::now_v7().to_string())
            .bind(id)
            .bind(sauvbusard_server::auth::pat::hash(&secret))
            .execute(&app.state.pool)
            .await
            .expect("token");
        let (s, _, v) = app
            .send(Method::GET, "/snapshot/manifest.json", Some(&secret), None)
            .await;
        if expect {
            not_refused(s, &v);
        } else {
            refused(s, &v, "data_manager");
        }
        let (s, _, v) = app
            .send(Method::GET, "/api/v1/observations", Some(&secret), None)
            .await;
        if expect {
            assert_eq!(s, StatusCode::OK, "{v}");
        } else {
            refused(s, &v, "data_manager");
        }
    }
}

async fn web_login(app: &TestApp, login: &str) -> (StatusCode, axum::http::HeaderMap, Value) {
    app.send_h(
        Method::POST,
        "/api/v1/auth/login",
        &WEB,
        Some(json!({"login": login, "password": PASSWORD, "session": "web"})),
    )
    .await
}

#[tokio::test]
async fn observers_get_no_web_session_but_keep_the_app() {
    let app = app().await;
    member(&app, 6, "observer", false).await;
    let (s, h, v) = web_login(&app, "grade_6").await;
    refused(s, &v, "confirmed_observer");
    assert!(h.get(header::SET_COOKIE).is_none());
    let families: i64 = app
        .count("SELECT COUNT(*) FROM refresh_tokens WHERE user_id IN (SELECT id FROM users WHERE pseudonym = 'grade_6')")
        .await;
    assert_eq!(families, 0);

    let (s, _, v) = app.login("grade_6", PASSWORD).await;
    assert_eq!(s, StatusCode::OK, "{v}");
    assert_eq!(v["user"]["role"], "observer");
    let access = v["access_token"].as_str().unwrap().to_string();
    let (s, _, v) = app
        .bearer(Method::GET, "/observations", &access, None)
        .await;
    assert_eq!(s, StatusCode::OK, "{v}");

    member(&app, 7, "confirmed_observer", false).await;
    let (s, _, v) = web_login(&app, "grade_7").await;
    assert_eq!(s, StatusCode::OK, "{v}");
}

#[tokio::test]
async fn lowering_a_grade_to_observer_closes_the_open_web_session() {
    let app = app().await;
    let id = member(&app, 8, "confirmed_observer", false).await;
    let (s, h, v) = web_login(&app, "grade_8").await;
    assert_eq!(s, StatusCode::OK, "{v}");
    let access = v["access_token"].as_str().unwrap().to_string();
    let cookie = h[header::SET_COOKIE]
        .to_str()
        .unwrap()
        .split(';')
        .next()
        .unwrap()
        .to_string();
    let (s, v) = app
        .put(
            &format!("/admin/users/{id}/role"),
            ADMIN,
            json!({"role": "observer"}),
        )
        .await;
    assert_eq!(s, StatusCode::OK, "{v}");
    let (s, _, v) = app.bearer(Method::GET, "/me", &access, None).await;
    refused(s, &v, "confirmed_observer");
    let mut headers = WEB.to_vec();
    headers.push(("cookie", cookie.as_str()));
    let (s, _, v) = app
        .send_h(Method::POST, "/api/v1/auth/refresh", &headers, None)
        .await;
    refused(s, &v, "confirmed_observer");
    let live = app
        .count(&format!(
            "SELECT COUNT(*) FROM refresh_tokens WHERE user_id = '{id}' AND revoked_at IS NULL"
        ))
        .await;
    assert_eq!(live, 0);
}

#[tokio::test]
async fn pending_registration_keeps_its_web_session_until_approved_as_observer() {
    let app = app().await;
    let (s, _, v) = app
        .send_h(
            Method::POST,
            "/api/v1/auth/register",
            &WEB,
            Some(json!({
                "pseudonym": "web_novice",
                "password": PASSWORD,
                "first_name": "Prénom",
                "last_name": "Fictif",
                "email": "web_novice@example.test",
                "accepted_privacy_policy_version": app.state.config.privacy_policy_version,
                "accepted_terms_version": app.state.config.terms_version,
                "session": "web",
            })),
        )
        .await;
    assert_eq!(s, StatusCode::CREATED, "{v}");
    assert_eq!(v["user"]["role"], "observer");
    let id = v["user"]["id"].as_str().unwrap().to_string();
    let access = v["access_token"].as_str().unwrap().to_string();
    let (s, _, v) = app.bearer(Method::GET, "/me", &access, None).await;
    assert_eq!(s, StatusCode::OK, "{v}");
    let (s, v) = app
        .put(
            &format!("/admin/users/{id}/status"),
            ADMIN,
            json!({"status": "active"}),
        )
        .await;
    assert_eq!(s, StatusCode::OK, "{v}");
    assert_eq!(v["role"], "observer");
    let (s, _, v) = app.bearer(Method::GET, "/me", &access, None).await;
    refused(s, &v, "confirmed_observer");
}

#[tokio::test]
async fn approval_sets_the_chosen_grade_and_journals_it() {
    let app = app().await;
    let (_, v) = app.register("choisi_grade").await;
    let id = v["user"]["id"].as_str().unwrap().to_string();
    let (s, v) = app
        .put(
            &format!("/admin/users/{id}/status"),
            ADMIN,
            json!({"status": "active", "role": "unknown"}),
        )
        .await;
    assert_eq!(s, StatusCode::UNPROCESSABLE_ENTITY, "{v}");
    let (s, v) = app
        .put(
            &format!("/admin/users/{id}/status"),
            ADMIN,
            json!({"status": "active", "role": "data_manager"}),
        )
        .await;
    assert_eq!(s, StatusCode::OK, "{v}");
    assert_eq!(v["role"], "data_manager");
    let (s, v) = app.get("/me/security-events", &id).await;
    assert_eq!(s, StatusCode::OK, "{v}");
    let approved = v
        .as_array()
        .unwrap()
        .iter()
        .find(|e| e["kind"] == "approved")
        .unwrap();
    assert_eq!(approved["role"], "data_manager");
    let (s, v) = app
        .put(
            &format!("/admin/users/{id}/status"),
            ADMIN,
            json!({"status": "suspended", "role": "admin"}),
        )
        .await;
    assert_eq!(s, StatusCode::UNPROCESSABLE_ENTITY, "{v}");

    let (_, v) = app.register("lot_grade").await;
    let other = v["user"]["id"].as_str().unwrap().to_string();
    let (s, v) = app
        .post(
            "/admin/users/bulk",
            ADMIN,
            json!({"action": "approve", "user_ids": [other], "role": "confirmed_observer"}),
        )
        .await;
    assert_eq!(s, StatusCode::OK, "{v}");
    assert_eq!(v["results"][0]["ok"], true, "{v}");
    let role: String = sqlx::query_scalar("SELECT role FROM users WHERE id = ?")
        .bind(&other)
        .fetch_one(&app.state.pool)
        .await
        .unwrap();
    assert_eq!(role, "confirmed_observer");
    let (s, v) = app
        .post(
            "/admin/users/bulk",
            ADMIN,
            json!({"action": "suspend", "user_ids": [other], "role": "admin"}),
        )
        .await;
    assert_eq!(s, StatusCode::UNPROCESSABLE_ENTITY, "{v}");
}

#[tokio::test]
async fn role_change_is_journaled_with_the_new_grade() {
    let app = app().await;
    let id = member(&app, 9, "confirmed_observer", false).await;
    let (s, v) = app
        .put(
            &format!("/admin/users/{id}/role"),
            ADMIN,
            json!({"role": "data_manager"}),
        )
        .await;
    assert_eq!(s, StatusCode::OK, "{v}");
    let (_, v) = app.get("/me/security-events", &id).await;
    let changed = v
        .as_array()
        .unwrap()
        .iter()
        .find(|e| e["kind"] == "role_changed")
        .unwrap();
    assert_eq!(changed["role"], "data_manager");
    assert_eq!(changed["by_admin"], true);
    let detail: String = sqlx::query_scalar(
        "SELECT detail FROM admin_events WHERE action = 'role_changed' AND target_id = ?",
    )
    .bind(&id)
    .fetch_one(&app.state.pool)
    .await
    .unwrap();
    let detail: Value = serde_json::from_str(&detail).unwrap();
    assert_eq!(detail["role"], "data_manager");
    assert_eq!(detail["previous_role"], "confirmed_observer");
    let (s, v) = app
        .put(
            &format!("/admin/users/{id}/role"),
            ADMIN,
            json!({"role": "coordinator"}),
        )
        .await;
    assert_eq!(s, StatusCode::UNPROCESSABLE_ENTITY, "{v}");
    let (s, v) = app
        .put(
            &format!("/admin/users/{id}/role"),
            &id,
            json!({"role": "admin"}),
        )
        .await;
    assert_eq!(s, StatusCode::FORBIDDEN, "{v}");
}

#[tokio::test]
async fn sector_responsibility_works_on_every_grade_but_observer() {
    let app = app().await;
    for (n, role) in [
        (10, "confirmed_observer"),
        (11, "data_manager"),
        (12, "admin"),
    ] {
        let id = member(&app, n, role, false).await;
        let (s, v) = app
            .put(
                &format!("/admin/users/{id}/role"),
                ADMIN,
                json!({"role": role, "sector_ids": [SECTOR]}),
            )
            .await;
        assert_eq!(s, StatusCode::OK, "{role} {v}");
        let (s, v) = call(&app, Method::GET, "/api/v1/me", &id, false).await;
        assert_eq!(s, StatusCode::OK);
        assert_eq!(v["coordinator_sector_ids"], json!([SECTOR]), "{role}");
        let (s, v) = call(
            &app,
            Method::GET,
            &format!("/api/v1/nests/{NEST}"),
            &id,
            false,
        )
        .await;
        assert_eq!(s, StatusCode::OK, "{role} {v}");
        assert!(v["farmer_contact"].is_string(), "{role} {v}");
        let to = if n == 11 {
            "suspected"
        } else {
            "failed_protected"
        };
        let (s, _, v) = app
            .send(
                Method::POST,
                &format!("/api/v1/nests/{NEST}/status"),
                Some(&bearer(&id, false)),
                Some(json!({"to_status": to})),
            )
            .await;
        assert_eq!(
            (s, v["status"].as_str()),
            (StatusCode::OK, Some(to)),
            "{role} {v}"
        );
        let (s, _, v) = app
            .send(
                Method::GET,
                &format!("/api/v1/exports/nests.csv?exact=true&sector_id={SECTOR}"),
                Some(&bearer(&id, false)),
                None,
            )
            .await;
        assert_eq!(s, StatusCode::OK, "{role} {v}");
        if n == 10 {
            let (s, v) = call(
                &app,
                Method::GET,
                "/api/v1/exports/nests.csv?exact=true&sector_id=other-sector",
                &id,
                false,
            )
            .await;
            refused(s, &v, "data_manager");
        }
    }
    let observer = member(&app, 13, "observer", false).await;
    let (s, v) = app
        .put(
            &format!("/admin/users/{observer}/role"),
            ADMIN,
            json!({"role": "observer", "sector_ids": [SECTOR]}),
        )
        .await;
    assert_eq!(s, StatusCode::UNPROCESSABLE_ENTITY, "{v}");
}

#[tokio::test]
async fn data_managers_correct_any_content_with_a_2fa_session() {
    let app = app().await;
    let without = member(&app, 14, "data_manager", true).await;
    let (s, v) = call(
        &app,
        Method::GET,
        &format!("/api/v1/nests/{NEST}"),
        &without,
        false,
    )
    .await;
    assert_eq!(s, StatusCode::OK);
    assert_eq!(v["farmer_contact"], Value::Null, "{v}");
    let status = app
        .send(
            Method::DELETE,
            &format!("/api/v1/nests/{NEST}"),
            Some(&bearer(&without, false)),
            None,
        )
        .await;
    assert_eq!(status.0, StatusCode::FORBIDDEN);
    assert_eq!(status.2["code"], "mfa_enrolment_required");
    let (s, v) = call(&app, Method::GET, "/api/v1/admin/trash", &without, false).await;
    assert_eq!(s, StatusCode::FORBIDDEN);
    assert_eq!(v["code"], "mfa_enrolment_required");

    let manager = member(&app, 15, "data_manager", true).await;
    let (s, v) = call(
        &app,
        Method::GET,
        &format!("/api/v1/nests/{NEST}"),
        &manager,
        true,
    )
    .await;
    assert_eq!(s, StatusCode::OK);
    assert!(v["farmer_contact"].is_string(), "{v}");
    let mut nest = v.clone();
    nest["remarks"] = json!("Corrigé par le manageur");
    nest["updated_at"] = json!("2026-12-01T00:00:00.000Z");
    let (s, _, v) = app
        .send(
            Method::PUT,
            &format!("/api/v1/nests/{NEST}"),
            Some(&bearer(&manager, true)),
            Some(nest),
        )
        .await;
    assert_eq!(s, StatusCode::OK, "{v}");
    let (s, _, _) = app
        .send(
            Method::DELETE,
            &format!("/api/v1/nests/{NEST}"),
            Some(&bearer(&manager, true)),
            None,
        )
        .await;
    assert_eq!(s, StatusCode::NO_CONTENT);
    let (s, v) = call(
        &app,
        Method::GET,
        "/api/v1/admin/trash?type=nest",
        &manager,
        true,
    )
    .await;
    assert_eq!(s, StatusCode::OK, "{v}");
    assert!(
        v["items"]
            .as_array()
            .unwrap()
            .iter()
            .any(|i| i["id"] == NEST)
    );
    let (s, _, v) = app
        .send(
            Method::DELETE,
            &format!("/api/v1/trash/nest/{NEST}"),
            Some(&bearer(&manager, true)),
            None,
        )
        .await;
    refused(s, &v, "admin");
    let (s, v) = call(
        &app,
        Method::POST,
        &format!("/api/v1/trash/nest/{NEST}/restore"),
        &manager,
        true,
    )
    .await;
    assert_eq!(s, StatusCode::NO_CONTENT, "{v}");
    let logged = app
        .count(&format!(
            "SELECT COUNT(*) FROM admin_events WHERE actor_id = '{manager}' AND action IN ('content_deleted', 'content_restored')"
        ))
        .await;
    assert_eq!(logged, 2);

    let confirmed = member(&app, 16, "confirmed_observer", false).await;
    let (s, v) = call(&app, Method::GET, "/api/v1/admin/trash", &confirmed, false).await;
    refused(s, &v, "data_manager");
    let (s, _, v) = app
        .send(
            Method::DELETE,
            &format!("/api/v1/nests/{NEST}"),
            Some(&bearer(&confirmed, false)),
            None,
        )
        .await;
    assert_eq!(s, StatusCode::FORBIDDEN, "{v}");
    assert_eq!(v["code"], "forbidden");
}

#[tokio::test]
async fn admin_functions_still_require_a_2fa_session() {
    let app = app().await;
    let t = app.token_without_mfa(ADMIN);
    let (s, _, v) = app.bearer(Method::GET, "/admin/users", &t, None).await;
    assert_eq!(s, StatusCode::FORBIDDEN);
    assert_eq!(v["code"], "mfa_enrolment_required");
    let (s, v) = app.get("/admin/users?role=data_manager", ADMIN).await;
    assert_eq!(s, StatusCode::OK, "{v}");
    let (s, v) = app.get("/admin/users?role=coordinator", ADMIN).await;
    assert_eq!(s, StatusCode::UNPROCESSABLE_ENTITY, "{v}");
}
