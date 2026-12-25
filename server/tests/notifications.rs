mod common;

use axum::http::{HeaderMap, Method, StatusCode};
use chrono::Duration;
use common::push::*;
use common::*;
use sauvbusard_server::push::{Kind, apns_payload, fcm};
use sauvbusard_server::retention;
use serde_json::{Value, json};

fn mid(n: u32) -> String {
    format!("01900000-0000-7000-8000-{n:012}")
}

fn message(n: u32, title: &str, body: &str, audience: Value) -> Value {
    let mut v = json!({"id": mid(n), "title": title, "body": body});
    for (k, val) in audience.as_object().unwrap() {
        v[k] = val.clone();
    }
    v
}

fn everyone() -> Value {
    json!({"audience": "all"})
}

async fn send(app: &TestApp, body: Value) -> (StatusCode, HeaderMap, Value) {
    app.bearer(
        Method::POST,
        "/admin/notifications",
        &app.token(ADMIN),
        Some(body),
    )
    .await
}

async fn patch(app: &TestApp, token: &str, body: Value) -> (StatusCode, Value) {
    let (s, _, v) = app
        .bearer(
            Method::PATCH,
            "/me/notification-preferences",
            token,
            Some(body),
        )
        .await;
    (s, v)
}

async fn set_role(app: &TestApp, id: &str, role: &str) {
    sqlx::query("UPDATE users SET role = ? WHERE id = ?")
        .bind(role)
        .bind(id)
        .execute(&app.state.pool)
        .await
        .unwrap();
}

async fn member(app: &TestApp, name: &str, role: &str) -> (String, String) {
    let (id, session) = app.active_user(name).await;
    set_role(app, &id, role).await;
    (id, session)
}

async fn admin_row(app: &TestApp, n: u32) -> Value {
    let (_, v) = app.get("/admin/notifications", ADMIN).await;
    v["items"]
        .as_array()
        .unwrap()
        .iter()
        .find(|i| i["id"] == mid(n))
        .cloned()
        .expect("row")
}

#[tokio::test]
async fn preferences_default_on_and_follow_the_grade() {
    let app = TestApp::seeded().await;
    let (s, v) = app.get("/me/notification-preferences", ALICE).await;
    assert_eq!(s, StatusCode::OK);
    assert_eq!(v, json!({"messages": true}));
    let (_, v) = app.get("/me/notification-preferences", ADMIN).await;
    assert_eq!(v, json!({"registrations": true, "messages": true}));

    let alice = app.token(ALICE);
    let (s, v) = patch(&app, &alice, json!({"messages": false})).await;
    assert_eq!((s, v), (StatusCode::OK, json!({"messages": false})));
    let (s, v) = patch(&app, &alice, json!({"registrations": false})).await;
    assert_eq!(s, StatusCode::UNPROCESSABLE_ENTITY);
    assert_eq!(v["errors"][0]["field"], "registrations");

    let admin = app.token(ADMIN);
    let (_, v) = patch(&app, &admin, json!({"registrations": false})).await;
    assert_eq!(v, json!({"registrations": false, "messages": true}));
    set_role(&app, ADMIN, "observer").await;
    let (_, v) = app.get("/me/notification-preferences", ADMIN).await;
    assert_eq!(v, json!({"messages": true}));
    set_role(&app, ADMIN, "admin").await;
    let (_, v) = app.get("/me/notification-preferences", ADMIN).await;
    assert_eq!(v, json!({"registrations": false, "messages": true}));

    let (s, _, _) = app
        .anon(Method::GET, "/me/notification-preferences", None)
        .await;
    assert_eq!(s, StatusCode::UNAUTHORIZED);
}

#[tokio::test]
async fn preferences_patch_validates_kinds() {
    let app = TestApp::seeded().await;
    let admin = app.token(ADMIN);
    for (body, field) in [
        (json!({}), "body"),
        (json!([]), "body"),
        (json!({"unknown": true}), "unknown"),
        (json!({"messages": "yes"}), "messages"),
        (json!({"messages": 1}), "messages"),
        (json!({"messages": null}), "messages"),
    ] {
        let (s, v) = patch(&app, &admin, body.clone()).await;
        assert_eq!(s, StatusCode::UNPROCESSABLE_ENTITY, "{body}");
        assert_eq!(v["code"], "validation");
        assert_eq!(v["errors"][0]["field"], field, "{body}");
    }
    assert_eq!(
        app.count("SELECT COUNT(*) FROM notification_preferences")
            .await,
        0
    );
    patch(&app, &admin, json!({"registrations": false})).await;
    let (_, v) = patch(&app, &admin, json!({"messages": false})).await;
    assert_eq!(v, json!({"registrations": false, "messages": false}));
    let (_, v) = patch(&app, &admin, json!({"messages": true})).await;
    assert_eq!(v, json!({"registrations": false, "messages": true}));
}

#[tokio::test]
async fn admin_message_targets_grades_and_respects_preferences() {
    let (app, fake, _) = push_app(true).await;
    let (a, a_session) = member(&app, "membre_a", "confirmed_observer").await;
    let (_, b_session) = member(&app, "membre_b", "data_manager").await;
    let (c, c_session) = member(&app, "membre_c", "observer").await;
    let (_, pending) = app.register("membre_attente").await;
    let a_token = apns_token("a1", 1);
    let b_token = fcm_token("bravo", 2);
    add_device(&app, &a_session, "apns", &a_token).await;
    add_device(&app, &a_session, "apns", &apns_token("dead", 9)).await;
    add_device(&app, &b_session, "fcm", &b_token).await;
    add_device(&app, &c_session, "apns", &apns_token("c3", 3)).await;
    patch(&app, &c_session, json!({"messages": false})).await;
    quiet(&app, &fake).await;

    let (s, _, v) = send(
        &app,
        message(
            1,
            "Réunion",
            "Samedi 9 h\nau local",
            json!({"audience": "grades", "grades": ["observer", "data_manager"]}),
        ),
    )
    .await;
    assert_eq!(s, StatusCode::ACCEPTED, "{v}");
    assert_eq!(v["status"], "sending");
    assert_eq!(v["audience"], "grades");
    assert_eq!(v["grades"], json!(["observer", "data_manager"]));
    let expected = app
        .count("SELECT COUNT(*) FROM users WHERE status = 'active' AND role IN ('observer', 'data_manager')")
        .await;
    assert_eq!(v["targeted_accounts"], expected);
    app.state.push.flush().await;
    let hits = fake.take();
    assert_eq!(hits.len(), 1);
    assert_eq!(hits[0].path, FCM_SEND_PATH);
    assert_eq!(
        hits[0].body,
        fcm::message(
            &b_token,
            &Kind::AdminMessage {
                id: mid(1),
                title: "Réunion".into(),
                body: "Samedi 9 h\nau local".into()
            }
        )
    );
    let row = admin_row(&app, 1).await;
    assert_eq!(row["status"], "sent");
    assert_eq!(row["devices_targeted"], 1);
    assert_eq!(row["devices_delivered"], 1);
    assert_eq!(row["devices_failed"], 0);
    assert!(row["completed_at"].is_string());
    assert_eq!(
        app.count(&format!(
            "SELECT COUNT(*) FROM admin_notification_recipients WHERE notification_id = '{}' AND account_id = '{c}'",
            mid(1)
        ))
        .await,
        1
    );
    assert_eq!(
        app.count(&format!(
            "SELECT COUNT(*) FROM admin_notification_recipients WHERE account_id = '{}'",
            pending["user"]["id"].as_str().unwrap()
        ))
        .await,
        0
    );

    app.state.clock.advance(Duration::seconds(61));
    let (s, _, v) = send(&app, message(2, "Tous", "Bonjour", everyone())).await;
    assert_eq!(s, StatusCode::ACCEPTED, "{v}");
    assert_eq!(v["grades"], json!([]));
    app.state.push.flush().await;
    let mut hits = fake.take();
    hits.sort_by(|x, y| x.path.cmp(&y.path));
    let paths: Vec<_> = hits.iter().map(|h| h.path.clone()).collect();
    assert_eq!(
        paths,
        vec![
            format!("/3/device/{a_token}"),
            format!("/3/device/{}", apns_token("dead", 9)),
            FCM_SEND_PATH.to_string(),
        ]
    );
    assert_eq!(hits[0].headers["apns-collapse-id"], mid(2));
    assert_eq!(
        hits[0].body,
        apns_payload(&Kind::AdminMessage {
            id: mid(2),
            title: "Tous".into(),
            body: "Bonjour".into()
        })
    );
    let row = admin_row(&app, 2).await;
    assert_eq!(row["status"], "sent");
    assert_eq!(row["devices_targeted"], 3);
    assert_eq!(row["devices_delivered"], 2);
    assert_eq!(row["devices_failed"], 1);
    assert_eq!(devices_of(&app, &a).await, 1);

    let (s, _, v) = app
        .bearer(
            Method::POST,
            "/admin/notifications/preview",
            &app.token(ADMIN),
            Some(json!({"audience": "grades", "grades": ["confirmed_observer"]})),
        )
        .await;
    assert_eq!(s, StatusCode::OK, "{v}");
    assert_eq!(v["devices_targeted"], 1);
    assert!(v["targeted_accounts"].as_i64().unwrap() >= 1);
    let (_, _, v) = app
        .bearer(
            Method::POST,
            "/admin/notifications/preview",
            &app.token(ADMIN),
            Some(json!({"audience": "all"})),
        )
        .await;
    assert_eq!(v["devices_targeted"], 2);
    let (s, _, _) = app
        .bearer(
            Method::POST,
            "/admin/notifications/preview",
            &app.token(ADMIN),
            Some(json!({"audience": "grades", "grades": []})),
        )
        .await;
    assert_eq!(s, StatusCode::UNPROCESSABLE_ENTITY);
    assert_eq!(
        app.count("SELECT COUNT(*) FROM admin_notifications").await,
        2
    );
}

#[tokio::test]
async fn admin_message_is_idempotent_on_id() {
    let (app, fake, _) = push_app(true).await;
    let (_, session) = member(&app, "membre_idem", "confirmed_observer").await;
    add_device(&app, &session, "apns", &apns_token("a1", 1)).await;
    quiet(&app, &fake).await;
    let (s, _, first) = send(&app, message(1, "Titre", "Texte", everyone())).await;
    assert_eq!(s, StatusCode::ACCEPTED, "{first}");
    app.state.push.flush().await;
    assert_eq!(fake.take().len(), 1);
    let (s, _, again) = send(&app, message(1, "Autre", "Autre texte", everyone())).await;
    assert_eq!(s, StatusCode::OK, "{again}");
    assert_eq!(again["id"], first["id"]);
    assert_eq!(again["title"], "Titre");
    assert_eq!(again["status"], "sent");
    app.state.push.flush().await;
    assert!(fake.take().is_empty());
    assert_eq!(
        app.count("SELECT COUNT(*) FROM admin_notifications").await,
        1
    );
}

#[tokio::test]
async fn admin_message_duplicates_and_bursts_are_refused() {
    let app = TestApp::seeded().await;
    let (s, _, _) = send(&app, message(1, "Titre", "Texte", everyone())).await;
    assert_eq!(s, StatusCode::ACCEPTED);
    let (s, _, v) = send(&app, message(2, "Titre", "Texte", everyone())).await;
    assert_eq!(
        (s, v["code"].as_str()),
        (StatusCode::CONFLICT, Some("notification_duplicate"))
    );
    let (s, headers, v) = send(&app, message(3, "Autre", "Texte", everyone())).await;
    assert_eq!(
        (s, v["code"].as_str()),
        (StatusCode::TOO_MANY_REQUESTS, Some("rate_limited"))
    );
    let wait: u64 = headers["retry-after"].to_str().unwrap().parse().unwrap();
    assert!((1..=60).contains(&wait));
    assert_eq!(
        app.count("SELECT COUNT(*) FROM admin_notifications").await,
        1
    );

    app.state.clock.advance(Duration::seconds(61));
    let (s, _, v) = send(&app, message(3, "Autre", "Texte", everyone())).await;
    assert_eq!(s, StatusCode::ACCEPTED, "{v}");
    app.state.clock.advance(Duration::seconds(61));
    let public = json!({"audience": "grades", "grades": ["admin"]});
    let (s, _, v) = send(&app, message(4, "Titre", "Texte", public)).await;
    assert_eq!(s, StatusCode::ACCEPTED, "{v}");

    app.state.push.flush().await;
    sqlx::query("UPDATE admin_notifications SET status = 'interrupted' WHERE id = ?")
        .bind(mid(1))
        .execute(&app.state.pool)
        .await
        .unwrap();
    app.state.clock.advance(Duration::seconds(61));
    let (s, _, v) = send(&app, message(5, "Titre", "Texte", everyone())).await;
    assert_eq!(s, StatusCode::ACCEPTED, "{v}");
    app.state.clock.advance(Duration::hours(25));
    let (s, _, v) = send(&app, message(6, "Titre", "Texte", everyone())).await;
    assert_eq!(s, StatusCode::ACCEPTED, "{v}");
    app.state.push.flush().await;
}

#[tokio::test]
async fn admin_message_validation() {
    let app = TestApp::seeded().await;
    let long = |n: usize| "é".repeat(n);
    let bad: Vec<(Value, &str)> = vec![
        (
            json!({"id": "01900000-0000-7000-8000-00000000000A", "title": "t", "body": "b", "audience": "all"}),
            "id",
        ),
        (
            json!({"id": "pas-un-uuid", "title": "t", "body": "b", "audience": "all"}),
            "id",
        ),
        (message(1, "", "b", everyone()), "title"),
        (message(1, "   ", "b", everyone()), "title"),
        (message(1, &long(61), "b", everyone()), "title"),
        (message(1, "a\tb", "b", everyone()), "title"),
        (message(1, "a\nb", "b", everyone()), "title"),
        (message(1, "t", "", everyone()), "body"),
        (message(1, "t", &long(301), everyone()), "body"),
        (message(1, "t", "a\rb", everyone()), "body"),
        (message(1, "t", "a\u{0}b", everyone()), "body"),
        (
            message(1, "t", "b", json!({"audience": "nobody"})),
            "audience",
        ),
        (
            message(1, "t", "b", json!({"audience": "all", "grades": ["admin"]})),
            "grades",
        ),
        (
            message(1, "t", "b", json!({"audience": "grades"})),
            "grades",
        ),
        (
            message(1, "t", "b", json!({"audience": "grades", "grades": []})),
            "grades",
        ),
        (
            message(
                1,
                "t",
                "b",
                json!({"audience": "grades", "grades": ["chef"]}),
            ),
            "grades",
        ),
        (
            message(
                1,
                "t",
                "b",
                json!({"audience": "grades", "grades": ["admin", "admin"]}),
            ),
            "grades",
        ),
    ];
    for (body, field) in bad {
        let (s, _, v) = send(&app, body.clone()).await;
        assert_eq!(s, StatusCode::UNPROCESSABLE_ENTITY, "{body}");
        assert_eq!(v["code"], "validation");
        assert!(
            v["errors"]
                .as_array()
                .unwrap()
                .iter()
                .any(|e| e["field"] == field),
            "{body} {v}"
        );
    }
    assert_eq!(
        app.count("SELECT COUNT(*) FROM admin_notifications").await,
        0
    );

    let (s, _, v) = send(
        &app,
        message(
            2,
            &format!(" {} ", long(60)),
            &format!("{}\n{}", long(100), long(199)),
            json!({"audience": "all", "grades": []}),
        ),
    )
    .await;
    assert_eq!(s, StatusCode::ACCEPTED, "{v}");
    assert_eq!(v["title"], long(60));
    app.state.clock.advance(Duration::seconds(61));
    let all_grades = json!({"audience": "grades", "grades": ["observer", "confirmed_observer", "data_manager", "admin"]});
    let (s, _, v) = send(&app, message(3, "x", "y", all_grades)).await;
    assert_eq!(s, StatusCode::ACCEPTED, "{v}");
    assert_eq!(
        v["grades"],
        json!(["observer", "confirmed_observer", "data_manager", "admin"])
    );
}

#[tokio::test]
async fn admin_message_history_paginates_with_counts() {
    let app = TestApp::seeded().await;
    for n in 1..=3 {
        let (s, _, v) = send(&app, message(n, &format!("Titre {n}"), "Texte", everyone())).await;
        assert_eq!(s, StatusCode::ACCEPTED, "{v}");
        app.state.push.flush().await;
        app.state.clock.advance(Duration::seconds(61));
    }
    sqlx::query("INSERT INTO admin_notifications (id, author_id, title, body, audience, created_at) VALUES (?, NULL, 'Ancien', 'Texte', 'all', '2000-01-01T00:00:00.000Z')")
        .bind(mid(9))
        .execute(&app.state.pool)
        .await
        .unwrap();
    let (s, page1) = app.get("/admin/notifications?limit=2", ADMIN).await;
    assert_eq!(s, StatusCode::OK, "{page1}");
    let ids: Vec<_> = page1["items"]
        .as_array()
        .unwrap()
        .iter()
        .map(|i| i["id"].clone())
        .collect();
    assert_eq!(ids, vec![json!(mid(3)), json!(mid(2))]);
    let cursor = page1["next_cursor"].as_str().unwrap();
    let (_, page2) = app
        .get(
            &format!("/admin/notifications?limit=2&cursor={cursor}"),
            ADMIN,
        )
        .await;
    let ids: Vec<_> = page2["items"]
        .as_array()
        .unwrap()
        .iter()
        .map(|i| i["id"].clone())
        .collect();
    assert_eq!(ids, vec![json!(mid(1)), json!(mid(9))]);
    assert_eq!(page2["next_cursor"], Value::Null);
    let first = &page1["items"][0];
    assert_eq!(first["author_id"], ADMIN);
    assert!(first["author_pseudonym"].is_string());
    assert_eq!(first["status"], "sent");
    assert_eq!(first["devices_targeted"], 0);
    assert!(first["targeted_accounts"].as_i64().unwrap() >= 4);
    assert_eq!(page2["items"][1]["author_id"], Value::Null);
    assert_eq!(page2["items"][1]["author_pseudonym"], Value::Null);
    let (s, _) = app.get("/admin/notifications?limit=0", ADMIN).await;
    assert_eq!(s, StatusCode::UNPROCESSABLE_ENTITY);
    let (s, _) = app.get("/admin/notifications?cursor=%%", ADMIN).await;
    assert_ne!(s, StatusCode::OK);
}

#[tokio::test]
async fn members_read_their_messages_for_ninety_days() {
    let app = TestApp::seeded().await;
    let (s, _, v) = send(&app, message(1, "Titre", "Texte", everyone())).await;
    assert_eq!(s, StatusCode::ACCEPTED, "{v}");
    let (late, late_session) = app.active_user("arrive_apres").await;
    let _ = late;
    let (s, list) = app.get("/me/notifications", ALICE).await;
    assert_eq!(s, StatusCode::OK);
    let items = list["items"].as_array().unwrap();
    assert_eq!(items.len(), 1);
    let mut keys: Vec<_> = items[0].as_object().unwrap().keys().cloned().collect();
    keys.sort();
    assert_eq!(keys, ["body", "created_at", "id", "title"]);
    let (s, one) = app
        .get(&format!("/me/notifications/{}", mid(1)), ALICE)
        .await;
    assert_eq!(s, StatusCode::OK);
    assert_eq!(one["title"], "Titre");
    patch(&app, &app.token(ALICE), json!({"messages": false})).await;
    let (_, list) = app.get("/me/notifications", ALICE).await;
    assert_eq!(list["items"].as_array().unwrap().len(), 1);

    let (s, _, list) = app
        .bearer(Method::GET, "/me/notifications", &late_session, None)
        .await;
    assert_eq!(s, StatusCode::OK);
    assert!(list["items"].as_array().unwrap().is_empty());
    let (s, _, _) = app
        .bearer(
            Method::GET,
            &format!("/me/notifications/{}", mid(1)),
            &late_session,
            None,
        )
        .await;
    assert_eq!(s, StatusCode::NOT_FOUND);
    let (s, _) = app.get("/me/notifications?limit=101", ALICE).await;
    assert_eq!(s, StatusCode::UNPROCESSABLE_ENTITY);

    app.state.clock.advance(Duration::days(91));
    let (_, list) = app.get("/me/notifications", ALICE).await;
    assert!(list["items"].as_array().unwrap().is_empty());
    let (s, _) = app
        .get(&format!("/me/notifications/{}", mid(1)), ALICE)
        .await;
    assert_eq!(s, StatusCode::NOT_FOUND);
    assert_eq!(
        app.count("SELECT COUNT(*) FROM admin_notifications").await,
        1
    );
}

#[tokio::test]
async fn notification_routes_roles() {
    let app = TestApp::seeded().await;
    let (_, pending) = app.register("roles_attente").await;
    let pending = pending["access_token"].as_str().unwrap().to_string();
    let valid = message(1, "Titre", "Texte", everyone());
    let member_routes: Vec<(Method, String, Option<Value>)> = vec![
        (Method::GET, "/me/notification-preferences".into(), None),
        (
            Method::PATCH,
            "/me/notification-preferences".into(),
            Some(json!({"messages": true})),
        ),
        (Method::GET, "/me/notifications".into(), None),
        (Method::GET, format!("/me/notifications/{}", mid(1)), None),
        (
            Method::POST,
            "/me/push-devices/test".into(),
            Some(json!({})),
        ),
    ];
    let admin_routes: Vec<(Method, String, Option<Value>)> = vec![
        (Method::GET, "/admin/notifications".into(), None),
        (
            Method::POST,
            "/admin/notifications".into(),
            Some(valid.clone()),
        ),
        (
            Method::POST,
            "/admin/notifications/preview".into(),
            Some(json!({"audience": "all"})),
        ),
        (Method::GET, "/admin/push/status".into(), None),
    ];
    for (method, path, body) in member_routes.iter().chain(admin_routes.iter()) {
        let (s, _, _) = app.anon(method.clone(), path, body.clone()).await;
        assert_eq!(s, StatusCode::UNAUTHORIZED, "{method} {path}");
        let (s, _, v) = app
            .bearer(method.clone(), path, &pending, body.clone())
            .await;
        assert_eq!(
            (s, v["code"].as_str()),
            (StatusCode::FORBIDDEN, Some("account_pending")),
            "{method} {path}"
        );
    }
    for (method, path, body) in &member_routes {
        let (s, _, _) = app
            .bearer(method.clone(), path, &app.token(ALICE), body.clone())
            .await;
        assert_ne!(s, StatusCode::FORBIDDEN, "{method} {path}");
        let (s, _, _) = app
            .bearer(
                method.clone(),
                path,
                &app.token_without_mfa(ADMIN),
                body.clone(),
            )
            .await;
        assert_ne!(s, StatusCode::FORBIDDEN, "{method} {path}");
    }
    for (method, path, body) in &admin_routes {
        for user in [ALICE, COORD] {
            let (s, _, v) = app
                .bearer(method.clone(), path, &app.token(user), body.clone())
                .await;
            assert_eq!(
                (s, v["code"].as_str()),
                (StatusCode::FORBIDDEN, Some("forbidden")),
                "{method} {path}"
            );
        }
        let (s, _, v) = app
            .bearer(
                method.clone(),
                path,
                &app.token_without_mfa(ADMIN),
                body.clone(),
            )
            .await;
        assert_eq!(
            (s, v["code"].as_str()),
            (StatusCode::FORBIDDEN, Some("mfa_enrolment_required")),
            "{method} {path}"
        );
    }
    assert_eq!(
        app.count("SELECT COUNT(*) FROM admin_notifications").await,
        0
    );
}

#[tokio::test]
async fn messages_are_purged_after_ninety_days() {
    let app = TestApp::seeded().await;
    send(&app, message(1, "Ancien", "Texte", everyone())).await;
    app.state.push.flush().await;
    app.state.clock.advance(Duration::days(91));
    send(&app, message(2, "Récent", "Texte", everyone())).await;
    app.state.push.flush().await;
    let report = retention::purge_at(
        &app.state.pool,
        app.state.photos.as_ref(),
        app.state.clock.now(),
    )
    .await
    .expect("purge");
    assert_eq!(report.admin_notifications, 1);
    assert_eq!(
        app.count("SELECT COUNT(*) FROM admin_notifications").await,
        1
    );
    assert_eq!(
        app.count(&format!(
            "SELECT COUNT(*) FROM admin_notification_recipients WHERE notification_id = '{}'",
            mid(1)
        ))
        .await,
        0
    );
    assert!(
        app.count(&format!(
            "SELECT COUNT(*) FROM admin_notification_recipients WHERE notification_id = '{}'",
            mid(2)
        ))
        .await
            > 0
    );
}

#[tokio::test]
async fn interrupted_sends_are_marked_at_startup() {
    let app = TestApp::seeded().await;
    send(&app, message(1, "Fini", "Texte", everyone())).await;
    app.state.push.flush().await;
    sqlx::query("INSERT INTO admin_notifications (id, author_id, title, body, audience, created_at) VALUES (?, ?, 'En cours', 'Texte', 'all', '2026-01-01T00:00:00.000Z')")
        .bind(mid(2))
        .bind(ADMIN)
        .execute(&app.state.pool)
        .await
        .unwrap();
    assert_eq!(
        sauvbusard_server::push::mark_interrupted(&app.state.pool)
            .await
            .unwrap(),
        1
    );
    assert_eq!(admin_row(&app, 2).await["status"], "interrupted");
    assert_eq!(admin_row(&app, 1).await["status"], "sent");
}

#[tokio::test]
async fn migration_0028_applies_on_a_populated_base() {
    let dir = tempfile::tempdir().expect("tempdir");
    let pool = sauvbusard_server::db::connect(&format!("sqlite://{}/old.db", dir.path().display()))
        .await
        .expect("db");
    sqlx::migrate!("./migrations")
        .run_to(27, &pool)
        .await
        .expect("migrate to 0027");
    for id in ["u-old", "u-new"] {
        sqlx::query("INSERT INTO users (id, pseudonym, password_hash, role, status, created_at, updated_at, last_seen_at) VALUES (?, ?, 'x', 'admin', 'active', '2026-01-01T00:00:00.000Z', '2026-01-01T00:00:00.000Z', '2026-01-01T00:00:00.000Z')")
            .bind(id)
            .bind(format!("pseudo_{id}"))
            .execute(&pool)
            .await
            .expect("user");
    }
    sqlx::query("INSERT INTO push_devices (id, account_id, platform, token, created_at, last_used_at) VALUES ('d1', 'u-old', 'apns', 'ab', '2026-03-02T00:00:00.000Z', '2026-03-02T00:00:00.000Z')")
        .execute(&pool)
        .await
        .expect("device");
    sauvbusard_server::db::migrate(&pool)
        .await
        .expect("migrate to latest");
    let devices: i64 = sqlx::query_scalar("SELECT COUNT(*) FROM push_devices")
        .fetch_one(&pool)
        .await
        .unwrap();
    assert_eq!(devices, 1);
    sqlx::query("INSERT INTO notification_preferences (account_id, kind, enabled, updated_at) VALUES ('u-old', 'messages', 0, '2026-03-02T00:00:00.000Z')")
        .execute(&pool)
        .await
        .expect("preference");
    for (kind, enabled) in [("", 1), ("messages", 2)] {
        let refused = sqlx::query("INSERT INTO notification_preferences (account_id, kind, enabled, updated_at) VALUES ('u-new', ?, ?, 'x')")
            .bind(kind)
            .bind(enabled)
            .execute(&pool)
            .await;
        assert!(refused.is_err(), "{kind} {enabled}");
    }
    sqlx::query("INSERT INTO admin_notifications (id, author_id, title, body, audience, created_at) VALUES ('n1', 'u-old', 'Titre', 'Texte', 'all', '2026-03-02T00:00:00.000Z')")
        .execute(&pool)
        .await
        .expect("notification");
    sqlx::query("INSERT INTO admin_notification_recipients (notification_id, account_id) VALUES ('n1', 'u-new')")
        .execute(&pool)
        .await
        .expect("recipient");
    for (status, audience, title) in [
        ("done", "all", "t"),
        ("sent", "everyone", "t"),
        ("sent", "all", ""),
    ] {
        let refused = sqlx::query("INSERT INTO admin_notifications (id, title, body, audience, status, created_at) VALUES ('n2', ?, 'b', ?, ?, 'x')")
            .bind(title)
            .bind(audience)
            .bind(status)
            .execute(&pool)
            .await;
        assert!(refused.is_err(), "{status} {audience} {title}");
    }
    let violations: Vec<(String,)> =
        sqlx::query_as("SELECT \"table\" FROM pragma_foreign_key_check")
            .fetch_all(&pool)
            .await
            .expect("fk check");
    assert!(violations.is_empty());
    sqlx::query("DELETE FROM users WHERE id = 'u-old'")
        .execute(&pool)
        .await
        .expect("erase author");
    let author: Option<String> =
        sqlx::query_scalar("SELECT author_id FROM admin_notifications WHERE id = 'n1'")
            .fetch_one(&pool)
            .await
            .unwrap();
    assert_eq!(author, None);
    let prefs: i64 = sqlx::query_scalar("SELECT COUNT(*) FROM notification_preferences")
        .fetch_one(&pool)
        .await
        .unwrap();
    assert_eq!(prefs, 0);
    sqlx::query("DELETE FROM users WHERE id = 'u-new'")
        .execute(&pool)
        .await
        .expect("erase recipient");
    let recipients: i64 = sqlx::query_scalar("SELECT COUNT(*) FROM admin_notification_recipients")
        .fetch_one(&pool)
        .await
        .unwrap();
    assert_eq!(recipients, 0);
}

#[tokio::test]
async fn export_includes_preferences_devices_and_authored_messages() {
    let (app, fake, _) = push_app(true).await;
    let admin = app.token(ADMIN);
    let token = apns_token("a1", 1);
    add_device(&app, &admin, "apns", &token).await;
    patch(&app, &admin, json!({"messages": false})).await;
    quiet(&app, &fake).await;
    let (s, _, v) = send(
        &app,
        message(
            1,
            "Titre",
            "Texte",
            json!({"audience": "grades", "grades": ["admin"]}),
        ),
    )
    .await;
    assert_eq!(s, StatusCode::ACCEPTED, "{v}");
    app.state.push.flush().await;

    let (s, export) = app.get("/me/export", ADMIN).await;
    assert_eq!(s, StatusCode::OK);
    assert_eq!(
        export["notification_preferences"],
        json!({"messages": false})
    );
    let devices = export["push_devices"].as_array().unwrap();
    assert_eq!(devices.len(), 1);
    let mut keys: Vec<_> = devices[0].as_object().unwrap().keys().cloned().collect();
    keys.sort();
    assert_eq!(keys, ["created_at", "id", "last_used_at", "platform"]);
    assert!(!export.to_string().contains(&token));
    let authored = export["admin_notifications_authored"].as_array().unwrap();
    assert_eq!(authored.len(), 1);
    assert_eq!(authored[0]["id"], mid(1));
    assert_eq!(authored[0]["grades"], json!(["admin"]));
    let mut keys: Vec<_> = authored[0].as_object().unwrap().keys().cloned().collect();
    keys.sort();
    assert_eq!(
        keys,
        ["audience", "body", "created_at", "grades", "id", "title"]
    );

    let (_, export) = app.get("/me/export", ALICE).await;
    assert_eq!(export["notification_preferences"], json!({}));
    assert_eq!(export["push_devices"], json!([]));
    assert_eq!(export["admin_notifications_authored"], json!([]));
}
