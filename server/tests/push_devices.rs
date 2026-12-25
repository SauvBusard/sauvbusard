mod common;

use axum::http::{Method, StatusCode, Version};
use chrono::Duration;
use common::push::*;
use common::*;
use jsonwebtoken::{Algorithm, DecodingKey, Validation};
use sauvbusard_server::push::{Kind, apns_payload, fcm};
use serde_json::{Value, json};

#[tokio::test]
async fn admins_register_list_refresh_and_remove_push_devices() {
    let (app, fake, _) = push_app(true).await;
    let admin = app.token(ADMIN);
    let (other, other_session) = second_admin(&app, "admin_bis").await;
    quiet(&app, &fake).await;

    let upper = apns_token("ABCDEF", 1);
    let (s, first) = add_device(&app, &admin, "apns", &upper).await;
    assert_eq!(s, StatusCode::CREATED, "{first}");
    assert_eq!(first["platform"], "apns");
    assert_eq!(first["created_at"], first["last_used_at"]);
    assert!(first.get("token").is_none());
    let stored: String = sqlx::query_scalar("SELECT token FROM push_devices WHERE id = ?")
        .bind(first["id"].as_str().unwrap())
        .fetch_one(&app.state.pool)
        .await
        .unwrap();
    assert_eq!(stored, upper.to_ascii_lowercase());

    let (s, again) = add_device(&app, &admin, "apns", &upper.to_ascii_lowercase()).await;
    assert_eq!(s, StatusCode::OK, "{again}");
    assert_eq!(again["id"], first["id"]);
    assert_eq!(again["created_at"], first["created_at"]);
    assert!(again["last_used_at"].as_str() > first["last_used_at"].as_str());

    let (s, up) = add_device(&app, &admin, "fcm", &fcm_token("abcfcm", 1)).await;
    assert_eq!(s, StatusCode::CREATED, "{up}");

    let (s, list) = app.get("/me/push-devices", ADMIN).await;
    assert_eq!(s, StatusCode::OK);
    let list = list.as_array().unwrap().clone();
    assert_eq!(list.len(), 2);
    for d in &list {
        let mut keys: Vec<_> = d.as_object().unwrap().keys().cloned().collect();
        keys.sort();
        assert_eq!(keys, ["created_at", "id", "last_used_at", "platform"]);
    }
    let fcm = fcm_token("abcfcm", 1);
    let apns = upper.to_ascii_lowercase();
    assert!(!list.iter().any(|d| {
        let d = d.to_string();
        d.contains(&fcm) || d.contains(&apns)
    }));
    assert!(list.iter().any(|d| d["platform"] == "fcm"));

    let up_id = up["id"].as_str().unwrap();
    let (s, _, _) = app
        .bearer(
            Method::DELETE,
            &format!("/me/push-devices/{up_id}"),
            &other_session,
            None,
        )
        .await;
    assert_eq!(s, StatusCode::NOT_FOUND);
    assert_eq!(devices_of(&app, ADMIN).await, 2);
    assert_eq!(
        app.delete(&format!("/me/push-devices/{up_id}"), ADMIN)
            .await,
        StatusCode::NO_CONTENT
    );
    assert_eq!(
        app.delete(&format!("/me/push-devices/{up_id}"), ADMIN)
            .await,
        StatusCode::NOT_FOUND
    );
    assert_eq!(devices_of(&app, ADMIN).await, 1);
    assert_eq!(devices_of(&app, &other).await, 0);

    let (_, events) = app.get("/me/security-events", ADMIN).await;
    let kinds: Vec<(String, String, String)> = events
        .as_array()
        .unwrap()
        .iter()
        .filter(|e| e["kind"].as_str().unwrap().starts_with("push_device"))
        .map(|e| {
            (
                e["kind"].as_str().unwrap().to_string(),
                e["target_type"].as_str().unwrap().to_string(),
                e["target_id"].as_str().unwrap().to_string(),
            )
        })
        .collect();
    let first_id = first["id"].as_str().unwrap().to_string();
    assert_eq!(
        kinds,
        vec![
            (
                "push_device_removed".into(),
                "push_device".into(),
                up_id.to_string()
            ),
            (
                "push_device_registered".into(),
                "push_device".into(),
                up_id.to_string()
            ),
            (
                "push_device_registered".into(),
                "push_device".into(),
                first_id
            ),
        ]
    );
    assert!(!events.to_string().contains(&upper.to_ascii_lowercase()));
}

#[tokio::test]
async fn every_active_member_may_register_devices() {
    let (app, _fake, _) = push_app(true).await;
    let body = json!({"platform": "apns", "token": apns_token("a", 1)});
    let (s, v) = app.post("/me/push-devices", ALICE, body.clone()).await;
    assert_eq!(s, StatusCode::CREATED, "{v}");
    let (s, v) = app
        .post(
            "/me/push-devices",
            COORD,
            json!({"platform": "fcm", "token": fcm_token("coord", 1)}),
        )
        .await;
    assert_eq!(s, StatusCode::CREATED, "{v}");
    let (s, v) = app.get("/me/push-devices", COORD).await;
    assert_eq!(s, StatusCode::OK);
    assert_eq!(v.as_array().unwrap().len(), 1);
    let (s, _, v) = app
        .anon(Method::POST, "/me/push-devices", Some(body.clone()))
        .await;
    assert_eq!(
        (s, v["code"].as_str()),
        (StatusCode::UNAUTHORIZED, Some("unauthorized"))
    );
    let (s, _, _) = app.anon(Method::GET, "/me/push-devices", None).await;
    assert_eq!(s, StatusCode::UNAUTHORIZED);
    let (_, pending) = app.register("en_attente").await;
    let pending_token = pending["access_token"].as_str().unwrap();
    let (s, _, v) = app
        .bearer(Method::POST, "/me/push-devices", pending_token, Some(body))
        .await;
    assert_eq!(
        (s, v["code"].as_str()),
        (StatusCode::FORBIDDEN, Some("account_pending"))
    );
    assert_eq!(app.count("SELECT COUNT(*) FROM push_devices").await, 2);
}

#[tokio::test]
async fn device_validation_refuses_bad_tokens() {
    let (app, _fake, _) = push_app(true).await;
    let admin = app.token(ADMIN);
    let cases = [
        json!({"platform": "apns", "token": "zz".repeat(32)}),
        json!({"platform": "apns", "token": "ab".repeat(31)}),
        json!({"platform": "apns", "token": "a".repeat(201)}),
        json!({"platform": "apns", "token": ""}),
        json!({"platform": "fcm", "token": "a".repeat(99)}),
        json!({"platform": "fcm", "token": "a".repeat(4097)}),
        json!({"platform": "fcm", "token": format!("{}/x", "a".repeat(120))}),
        json!({"platform": "fcm", "token": format!("{} x", "a".repeat(120))}),
        json!({"platform": "fcm", "token": format!("https://evil.example.test/{}", "a".repeat(100))}),
        json!({"platform": "unifiedpush", "token": format!("https://push.example.test/up{}", "a".repeat(100))}),
        json!({"platform": "apns", "token": apns_token("a", 1), "app_version": "x".repeat(33)}),
        json!({"platform": "apns"}),
    ];
    for body in cases {
        let (s, _, v) = app
            .bearer(Method::POST, "/me/push-devices", &admin, Some(body.clone()))
            .await;
        assert_eq!(s, StatusCode::UNPROCESSABLE_ENTITY, "{body}");
        assert_eq!(v["code"], "validation", "{body}");
        assert!(
            v["errors"].as_array().is_some_and(|e| !e.is_empty()),
            "{body}"
        );
    }
    assert_eq!(app.count("SELECT COUNT(*) FROM push_devices").await, 0);
    let (s, v) = add_device(&app, &admin, "apns", &"F".repeat(200)).await;
    assert_eq!(s, StatusCode::CREATED, "{v}");
    for token in ["a".repeat(100), format!("{}:-_", "Z9".repeat(2046))] {
        let (s, v) = add_device(&app, &admin, "fcm", &token).await;
        assert_eq!(s, StatusCode::CREATED, "{v}");
    }
}

#[tokio::test]
async fn at_most_ten_devices_per_admin() {
    let (app, _fake, _) = push_app(true).await;
    let admin = app.token(ADMIN);
    for n in 0..10 {
        let (s, v) = add_device(&app, &admin, "apns", &apns_token("a", n)).await;
        assert_eq!(s, StatusCode::CREATED, "{v}");
    }
    let (s, v) = add_device(&app, &admin, "apns", &apns_token("a", 10)).await;
    assert_eq!(
        (s, v["code"].as_str()),
        (StatusCode::CONFLICT, Some("device_limit_reached"))
    );
    let (s, _) = add_device(&app, &admin, "apns", &apns_token("a", 3)).await;
    assert_eq!(s, StatusCode::OK);
    assert_eq!(devices_of(&app, ADMIN).await, 10);
}

#[tokio::test]
async fn a_token_registered_again_by_another_admin_moves_to_it() {
    let (app, fake, _) = push_app(true).await;
    let (other, other_session) = second_admin(&app, "admin_ter").await;
    quiet(&app, &fake).await;
    let token = apns_token("b", 7);
    let (_, first) = add_device(&app, &app.token(ADMIN), "apns", &token).await;
    let (s, moved) = add_device(&app, &other_session, "apns", &token).await;
    assert_eq!(s, StatusCode::CREATED, "{moved}");
    assert_ne!(moved["id"], first["id"]);
    assert_eq!(devices_of(&app, ADMIN).await, 0);
    assert_eq!(devices_of(&app, &other).await, 1);
}

async fn setup_two_admins(app: &TestApp, fake: &Fake) -> Vec<String> {
    let (_, other_session) = second_admin(app, "admin_quatre").await;
    let (observer, _) = app.active_user("observateur_push").await;
    app.state.push.flush().await;
    let admin = app.token(ADMIN);
    let a1 = apns_token("a1", 1);
    let a2 = apns_token("a2", 2);
    let android = fcm_token("admin1", 1);
    add_device(app, &admin, "apns", &a1).await;
    add_device(app, &admin, "fcm", &android).await;
    add_device(app, &other_session, "apns", &a2).await;
    sqlx::query("INSERT INTO push_devices (id, account_id, platform, token, created_at, last_used_at) VALUES ('stray', ?, 'apns', ?, '2026-01-01T00:00:00.000Z', '2026-01-01T00:00:00.000Z')")
        .bind(&observer)
        .bind(apns_token("cc", 3))
        .execute(&app.state.pool)
        .await
        .unwrap();
    quiet(app, fake).await;
    vec![a1, a2, android]
}

#[tokio::test]
async fn a_new_registration_notifies_every_admin_device_once_without_personal_data() {
    let (app, fake, _) = push_app(true).await;
    let tokens = setup_two_admins(&app, &fake).await;

    let (s, v) = app.register("candidate_secrete").await;
    assert_eq!(s, StatusCode::CREATED, "{v}");
    app.state.push.flush().await;
    let pending = app
        .count("SELECT COUNT(*) FROM users WHERE status = 'pending'")
        .await;
    assert!(pending >= 1);

    let mut hits = fake.take();
    hits.sort_by(|a, b| a.path.cmp(&b.path));
    let paths: Vec<_> = hits.iter().map(|h| h.path.clone()).collect();
    assert_eq!(
        paths,
        vec![
            format!("/3/device/{}", tokens[0]),
            format!("/3/device/{}", tokens[1]),
            FCM_SEND_PATH.to_string(),
        ]
    );
    let body = format!("Nouvelle demande d'inscription : {pending} en attente");
    for hit in &hits[..2] {
        assert_eq!(hit.version, Version::HTTP_2);
        assert_eq!(hit.headers["apns-topic"], "org.sauvbusard.app");
        assert_eq!(hit.headers["apns-push-type"], "alert");
        assert_eq!(hit.headers["apns-priority"], "10");
        assert_eq!(hit.headers["apns-collapse-id"], "registrations");
        assert_eq!(
            hit.body,
            json!({
                "aps": {
                    "alert": {"title": "SauvBusard", "body": body},
                    "sound": "default",
                    "thread-id": "registrations",
                },
                "route": "/admin/accounts?status=pending",
                "type": "registration_pending",
                "pending": pending,
            })
        );
        let jwt = hit.headers["authorization"]
            .strip_prefix("bearer ")
            .unwrap();
        let header = jsonwebtoken::decode_header(jwt).unwrap();
        assert_eq!(header.alg, Algorithm::ES256);
        assert_eq!(header.kid.as_deref(), Some(KEY_ID));
        let claims = verify_jwt(jwt);
        assert_eq!(claims["iss"], TEAM_ID);
    }
    let fcm = &hits[2];
    assert_eq!(fcm.headers["content-type"], "application/json");
    assert_eq!(fcm.headers["authorization"], "Bearer ya29.test-access");
    assert_eq!(
        fcm.body,
        json!({
            "message": {
                "token": tokens[2],
                "notification": {"title": "SauvBusard", "body": body},
                "data": {
                    "route": "/admin/accounts?status=pending",
                    "type": "registration_pending",
                    "pending": pending.to_string(),
                },
                "android": {
                    "priority": "high",
                    "collapse_key": "registrations",
                    "notification": {"tag": "registrations", "channel_id": "admin_registrations"},
                },
            }
        })
    );
    let token_requests = fake.take_token_requests();
    assert_eq!(token_requests.len(), 1);
    let form = &token_requests[0];
    assert_eq!(
        form.headers["content-type"],
        "application/x-www-form-urlencoded"
    );
    let assertion = form
        .raw
        .strip_prefix("grant_type=urn%3Aietf%3Aparams%3Aoauth%3Agrant-type%3Ajwt-bearer&assertion=")
        .expect("jwt bearer grant");
    let (header, claims) = verify_assertion(assertion);
    assert_eq!(
        header.kid.as_deref(),
        Some("0123456789abcdef0123456789abcdef01234567")
    );
    assert_eq!(claims["iss"], "push-test@sauvbusard-test.iam.example.test");
    assert_eq!(
        claims["scope"],
        "https://www.googleapis.com/auth/firebase.messaging"
    );
    assert_eq!(claims["aud"], "https://oauth2.googleapis.com/token");
    assert_eq!(
        claims["exp"].as_u64().unwrap() - claims["iat"].as_u64().unwrap(),
        3600
    );
    for hit in &hits {
        let all = format!("{:?}{}", hit.headers, hit.body);
        assert!(!all.contains("candidate_secrete"));
        assert!(!all.contains(&apns_token("cc", 3)));
    }
    let delivered: i64 = app
        .count("SELECT COUNT(*) FROM push_devices WHERE last_used_at > '2026-01-01T00:00:00.000Z' AND id != 'stray'")
        .await;
    assert_eq!(delivered, 3);
}

fn verify_assertion(jwt: &str) -> (jsonwebtoken::Header, Value) {
    use base64::Engine;
    let der = base64::engine::general_purpose::STANDARD
        .decode(FCM_PUBLIC_KEY.trim())
        .unwrap();
    let mut validation = Validation::new(Algorithm::RS256);
    validation.validate_exp = false;
    validation.validate_aud = false;
    validation.required_spec_claims.clear();
    let data = jsonwebtoken::decode::<Value>(jwt, &DecodingKey::from_rsa_der(&der), &validation)
        .expect("RS256 signature verifies with the public key");
    (data.header, data.claims)
}

fn verify_jwt(jwt: &str) -> Value {
    use base64::Engine;
    let point = base64::engine::general_purpose::STANDARD
        .decode(PUBLIC_KEY)
        .unwrap();
    let mut validation = Validation::new(Algorithm::ES256);
    validation.validate_exp = false;
    validation.required_spec_claims.clear();
    jsonwebtoken::decode::<Value>(jwt, &DecodingKey::from_ec_der(&point), &validation)
        .expect("signature verifies with the public key")
        .claims
}

#[tokio::test]
async fn notifications_are_coalesced_for_sixty_seconds() {
    let (app, fake, _) = push_app(true).await;
    setup_two_admins(&app, &fake).await;
    app.register("rafale_un").await;
    app.register("rafale_deux").await;
    app.state.push.flush().await;
    assert_eq!(fake.take().len(), 3);
    app.state.clock.advance(Duration::seconds(59));
    app.register("rafale_trois").await;
    app.state.push.flush().await;
    assert!(fake.take().is_empty());
    app.state.clock.advance(Duration::seconds(2));
    app.register("rafale_quatre").await;
    app.state.push.flush().await;
    let pending = app
        .count("SELECT COUNT(*) FROM users WHERE status = 'pending'")
        .await;
    let hits = fake.take();
    assert_eq!(hits.len(), 3);
    assert!(hits.iter().all(|h| pending_of(h) == pending));
    assert_eq!(fake.take_token_requests().len(), 1);
}

#[tokio::test]
async fn push_service_rejections_remove_devices() {
    let (app, fake, _) = push_app(true).await;
    let admin = app.token(ADMIN);
    let (_, android_admin) = second_admin(&app, "admin_android").await;
    app.state.push.flush().await;
    let tokens = [
        ("apns", apns_token("dead", 1), false),
        ("apns", apns_token("bad0", 2), false),
        ("apns", apns_token("deaf", 3), false),
        ("apns", apns_token("fee1", 4), true),
        ("apns", apns_token("0", 5), true),
        ("fcm", fcm_token("gone404", 6), false),
        ("fcm", fcm_token("badtok", 7), false),
        ("fcm", fcm_token("badpay", 8), true),
        ("fcm", fcm_token("quota", 9), true),
        ("fcm", fcm_token("boom", 10), true),
        ("fcm", fcm_token("alive", 11), true),
    ];
    for (platform, token, _) in &tokens {
        let owner = if *platform == "fcm" {
            &android_admin
        } else {
            &admin
        };
        let (s, v) = add_device(&app, owner, platform, token).await;
        assert_eq!(s, StatusCode::CREATED, "{v}");
    }
    quiet(&app, &fake).await;
    app.register("demande_rejet").await;
    app.state.push.flush().await;
    assert_eq!(fake.take().len(), tokens.len());
    for (platform, token, kept) in &tokens {
        let n: i64 = sqlx::query_scalar(
            "SELECT COUNT(*) FROM push_devices WHERE platform = ? AND token = ?",
        )
        .bind(platform)
        .bind(token)
        .fetch_one(&app.state.pool)
        .await
        .unwrap();
        assert_eq!(n, i64::from(*kept), "{token}");
    }
}

#[tokio::test]
async fn devices_die_with_suspension_password_change_and_deletion_request_but_survive_a_grade_change()
 {
    let (app, fake, _) = push_app(true).await;
    let mut admins = Vec::new();
    for name in [
        "admin_role",
        "admin_suspendu",
        "admin_mdp",
        "admin_depart",
        "admin_reset",
    ] {
        admins.push(second_admin(&app, name).await);
    }
    for (n, (_, session)) in admins.iter().enumerate() {
        let (s, v) = add_device(&app, session, "apns", &apns_token("e", n as u32)).await;
        assert_eq!(s, StatusCode::CREATED, "{v}");
    }
    quiet(&app, &fake).await;

    let (s, v) = app
        .put(
            &format!("/admin/users/{}/role", admins[0].0),
            ADMIN,
            json!({"role": "observer"}),
        )
        .await;
    assert_eq!(s, StatusCode::OK, "{v}");
    assert_eq!(devices_of(&app, &admins[0].0).await, 1);

    let (s, v) = app
        .put(
            &format!("/admin/users/{}/status", admins[1].0),
            ADMIN,
            json!({"status": "suspended", "reason": "test"}),
        )
        .await;
    assert_eq!(s, StatusCode::OK, "{v}");
    assert_eq!(devices_of(&app, &admins[1].0).await, 0);

    let (s, _, _) = app
        .bearer(
            Method::POST,
            "/me/password",
            &admins[2].1,
            Some(json!({"current_password": PASSWORD, "new_password": "another-password-2"})),
        )
        .await;
    assert_eq!(s, StatusCode::OK);
    assert_eq!(devices_of(&app, &admins[2].0).await, 0);

    let (s, _, _) = app
        .bearer(
            Method::DELETE,
            "/me",
            &admins[3].1,
            Some(json!({"password": PASSWORD, "observations": "anonymise"})),
        )
        .await;
    assert_eq!(s, StatusCode::ACCEPTED);
    assert_eq!(devices_of(&app, &admins[3].0).await, 0);

    let (s, v) = app
        .post(
            &format!("/admin/users/{}/reset-code", admins[4].0),
            ADMIN,
            json!({}),
        )
        .await;
    assert_eq!(s, StatusCode::CREATED, "{v}");
    let (s, _, _) = app
        .anon(
            Method::POST,
            "/auth/recover",
            Some(json!({"login": "admin_reset", "code": v["code"], "new_password": "another-password-3"})),
        )
        .await;
    assert_eq!(s, StatusCode::OK);
    assert_eq!(devices_of(&app, &admins[4].0).await, 0);
    assert_eq!(app.count("SELECT COUNT(*) FROM push_devices").await, 1);
}

#[tokio::test]
async fn push_is_off_without_apns_and_fcm_configuration() {
    let (app, fake, _) = push_app_with(false, false).await;
    let admin = app.token(ADMIN);
    let (s, v) = add_device(&app, &admin, "apns", &apns_token("f", 1)).await;
    assert_eq!(s, StatusCode::CREATED, "{v}");
    let (s, v) = add_device(&app, &admin, "fcm", &fcm_token("f", 1)).await;
    assert_eq!(s, StatusCode::CREATED, "{v}");
    let (s, v) = app.register("sans_push").await;
    assert_eq!(s, StatusCode::CREATED, "{v}");
    app.state.push.flush().await;
    assert!(fake.take().is_empty());
    assert!(fake.take_token_requests().is_empty());
}

#[tokio::test]
async fn each_platform_works_without_the_other() {
    let (app, fake, _) = push_app_with(false, true).await;
    let admin = app.token(ADMIN);
    add_device(&app, &admin, "apns", &apns_token("f", 2)).await;
    add_device(&app, &admin, "fcm", &fcm_token("solo", 2)).await;
    quiet(&app, &fake).await;
    app.register("seul_android").await;
    app.state.push.flush().await;
    let paths: Vec<_> = fake.take().into_iter().map(|h| h.path).collect();
    assert_eq!(paths, vec![FCM_SEND_PATH.to_string()]);
}

#[tokio::test]
async fn fcm_access_token_is_cached_between_sends() {
    let (app, fake, _) = push_app_with(false, true).await;
    let admin = app.token(ADMIN);
    add_device(&app, &admin, "fcm", &fcm_token("cache", 1)).await;
    quiet(&app, &fake).await;
    for n in 0..3 {
        app.register(&format!("cache_{n}")).await;
        app.state.push.flush().await;
        app.state.clock.advance(Duration::seconds(61));
    }
    assert_eq!(fake.take().len(), 3);
    assert_eq!(fake.take_token_requests().len(), 1);
}

#[test]
fn fcm_service_account_and_assertion_known_answer() {
    use base64::Engine;
    use base64::engine::general_purpose::{STANDARD, URL_SAFE_NO_PAD};
    use sauvbusard_server::push::apns::pem_der;
    use sauvbusard_server::push::fcm::{parse_service_account, pkcs8_to_pkcs1, sign_assertion};
    let account = parse_service_account(FCM_ACCOUNT).expect("json");
    assert_eq!(account.project_id, "sauvbusard-test");
    let b64 = parse_service_account(&STANDARD.encode(FCM_ACCOUNT)).expect("base64 json");
    assert_eq!(b64.client_email, account.client_email);
    assert!(parse_service_account("not json").is_none());
    let der = pkcs8_to_pkcs1(&pem_der(&account.private_key).unwrap()).expect("pkcs8");
    let key = jsonwebtoken::EncodingKey::from_rsa_der(&der);
    let jwt = sign_assertion(
        &key,
        Some("kid-1"),
        "push-test@sauvbusard-test.iam.example.test",
        "https://oauth2.googleapis.com/token",
        1_767_225_600,
    )
    .unwrap();
    let parts: Vec<&str> = jwt.split('.').collect();
    let header: Value = serde_json::from_slice(&URL_SAFE_NO_PAD.decode(parts[0]).unwrap()).unwrap();
    assert_eq!(
        header,
        json!({"alg": "RS256", "typ": "JWT", "kid": "kid-1"})
    );
    let claims: Value = serde_json::from_slice(&URL_SAFE_NO_PAD.decode(parts[1]).unwrap()).unwrap();
    assert_eq!(
        claims,
        json!({
            "iss": "push-test@sauvbusard-test.iam.example.test",
            "scope": "https://www.googleapis.com/auth/firebase.messaging",
            "aud": "https://oauth2.googleapis.com/token",
            "iat": 1_767_225_600,
            "exp": 1_767_229_200,
        })
    );
    assert_eq!(URL_SAFE_NO_PAD.decode(parts[2]).unwrap().len(), 256);
    assert_eq!(verify_assertion(&jwt).1, claims);
    let tampered = format!(
        "{}.{}.{}",
        parts[0],
        URL_SAFE_NO_PAD.encode(br#"{"iss":"x"}"#),
        parts[2]
    );
    let mut validation = Validation::new(Algorithm::RS256);
    validation.validate_exp = false;
    validation.validate_aud = false;
    validation.required_spec_claims.clear();
    let pubkey = STANDARD.decode(FCM_PUBLIC_KEY.trim()).unwrap();
    assert!(
        jsonwebtoken::decode::<Value>(&tampered, &DecodingKey::from_rsa_der(&pubkey), &validation)
            .is_err()
    );
    assert!(pkcs8_to_pkcs1(b"\x30\x03\x02\x01").is_none());
}

#[test]
fn apns_provider_token_known_answer() {
    use base64::Engine;
    use base64::engine::general_purpose::{STANDARD, URL_SAFE_NO_PAD};
    use sauvbusard_server::push::apns::{parse_p8, sign_provider_token};
    let der = parse_p8(KEY_P8).expect("pem");
    assert_eq!(parse_p8(&STANDARD.encode(KEY_P8)), Some(der.clone()));
    assert_eq!(parse_p8(&KEY_P8.replace('\n', "\\n")), Some(der.clone()));
    assert_eq!(parse_p8("not a key"), None);
    let key = jsonwebtoken::EncodingKey::from_ec_der(&der);
    let jwt = sign_provider_token(&key, KEY_ID, TEAM_ID, 1_767_225_600).unwrap();
    let parts: Vec<&str> = jwt.split('.').collect();
    assert_eq!(parts.len(), 3);
    let header: Value = serde_json::from_slice(&URL_SAFE_NO_PAD.decode(parts[0]).unwrap()).unwrap();
    assert_eq!(header, json!({"alg": "ES256", "kid": KEY_ID}));
    let claims: Value = serde_json::from_slice(&URL_SAFE_NO_PAD.decode(parts[1]).unwrap()).unwrap();
    assert_eq!(claims, json!({"iss": TEAM_ID, "iat": 1_767_225_600}));
    assert_eq!(URL_SAFE_NO_PAD.decode(parts[2]).unwrap().len(), 64);
    assert_eq!(verify_jwt(&jwt), claims);
    let tampered = format!(
        "{}.{}.{}",
        parts[0],
        URL_SAFE_NO_PAD.encode(br#"{"iss":"OTHER","iat":1}"#),
        parts[2]
    );
    let mut validation = Validation::new(Algorithm::ES256);
    validation.validate_exp = false;
    validation.required_spec_claims.clear();
    let point = STANDARD.decode(PUBLIC_KEY).unwrap();
    assert!(
        jsonwebtoken::decode::<Value>(&tampered, &DecodingKey::from_ec_der(&point), &validation)
            .is_err()
    );
}

#[tokio::test]
async fn migration_0015_keeps_the_security_journal() {
    let dir = tempfile::tempdir().expect("tempdir");
    let pool = sauvbusard_server::db::connect(&format!("sqlite://{}/old.db", dir.path().display()))
        .await
        .expect("db");
    sqlx::migrate!("./migrations")
        .run_to(14, &pool)
        .await
        .expect("migrate to 0014");
    sqlx::query("INSERT INTO users (id, pseudonym, password_hash, role, status, created_at, updated_at, last_seen_at) VALUES ('u-old', 'ancien_admin', 'x', 'admin', 'active', '2026-01-01T00:00:00.000Z', '2026-01-01T00:00:00.000Z', '2026-01-01T00:00:00.000Z')")
        .execute(&pool)
        .await
        .expect("user");
    sqlx::query("INSERT INTO account_events (id, user_id, kind, at, target_type, target_id) VALUES ('e1', 'u-old', 'token_created', '2026-03-01T00:00:00.000Z', 'personal_token', 't1')")
        .execute(&pool)
        .await
        .expect("event");
    sauvbusard_server::db::migrate(&pool)
        .await
        .expect("migrate to latest");
    let kept: Vec<(String, String, Option<String>)> =
        sqlx::query_as("SELECT id, kind, target_id FROM account_events ORDER BY id")
            .fetch_all(&pool)
            .await
            .expect("events");
    assert_eq!(
        kept,
        vec![("e1".into(), "token_created".into(), Some("t1".into()))]
    );
    sqlx::query("INSERT INTO account_events (id, user_id, kind, at, target_type, target_id) VALUES ('e2', 'u-old', 'push_device_registered', '2026-03-02T00:00:00.000Z', 'push_device', 'd1')")
        .execute(&pool)
        .await
        .expect("push event");
    sqlx::query("INSERT INTO push_devices (id, account_id, platform, token, created_at, last_used_at) VALUES ('d1', 'u-old', 'apns', 'ab', '2026-03-02T00:00:00.000Z', '2026-03-02T00:00:00.000Z')")
        .execute(&pool)
        .await
        .expect("device");
    let duplicate = sqlx::query("INSERT INTO push_devices (id, account_id, platform, token, created_at, last_used_at) VALUES ('d2', 'u-old', 'apns', 'ab', '2026-03-02T00:00:00.000Z', '2026-03-02T00:00:00.000Z')")
        .execute(&pool)
        .await;
    assert!(duplicate.is_err());
    let bad_platform = sqlx::query("INSERT INTO push_devices (id, account_id, platform, token, created_at, last_used_at) VALUES ('d3', 'u-old', 'unifiedpush', 'cd', '2026-03-02T00:00:00.000Z', '2026-03-02T00:00:00.000Z')")
        .execute(&pool)
        .await;
    assert!(bad_platform.is_err());
    let violations: Vec<(String,)> =
        sqlx::query_as("SELECT \"table\" FROM pragma_foreign_key_check")
            .fetch_all(&pool)
            .await
            .expect("fk check");
    assert!(violations.is_empty());
    sqlx::query("DELETE FROM users WHERE id = 'u-old'")
        .execute(&pool)
        .await
        .expect("erase");
    let left: i64 = sqlx::query_scalar("SELECT COUNT(*) FROM push_devices")
        .fetch_one(&pool)
        .await
        .unwrap();
    assert_eq!(left, 0);
}

async fn patch_preferences(app: &TestApp, token: &str, body: Value) -> (StatusCode, Value) {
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

#[tokio::test]
async fn registration_alerts_skip_admins_who_turned_them_off() {
    let (app, fake, _) = push_app(true).await;
    let tokens = setup_two_admins(&app, &fake).await;
    let (s, v) = patch_preferences(&app, &app.token(ADMIN), json!({"registrations": false})).await;
    assert_eq!(s, StatusCode::OK, "{v}");
    app.register("pref_un").await;
    app.state.push.flush().await;
    let paths: Vec<_> = fake.take().into_iter().map(|h| h.path).collect();
    assert_eq!(paths, vec![format!("/3/device/{}", tokens[1])]);
    patch_preferences(&app, &app.token(ADMIN), json!({"registrations": true})).await;
    app.state.clock.advance(Duration::seconds(61));
    app.register("pref_deux").await;
    app.state.push.flush().await;
    assert_eq!(fake.take().len(), 3);
}

#[tokio::test]
async fn a_failed_registration_alert_does_not_hold_the_sixty_second_window() {
    let (app, fake, _) = push_app(true).await;
    let admin = app.token(ADMIN);
    add_device(&app, &admin, "fcm", &fcm_token("boom", 1)).await;
    quiet(&app, &fake).await;
    app.register("echec_un").await;
    app.state.push.flush().await;
    assert_eq!(fake.take().len(), 1);
    app.register("echec_deux").await;
    app.state.push.flush().await;
    assert_eq!(fake.take().len(), 1);
}

async fn run_test(app: &TestApp, token: &str) -> (StatusCode, axum::http::HeaderMap, Value) {
    app.bearer(
        Method::POST,
        "/me/push-devices/test",
        token,
        Some(json!({})),
    )
    .await
}

#[tokio::test]
async fn push_test_reports_each_device_outcome() {
    let (app, fake, _) = push_app(true).await;
    let admin = app.token(ADMIN);
    patch_preferences(
        &app,
        &admin,
        json!({"registrations": false, "messages": false}),
    )
    .await;
    let mut ids = Vec::new();
    for (platform, token) in [
        ("apns", apns_token("a1", 1)),
        ("apns", apns_token("dead", 2)),
        ("fcm", fcm_token("boom", 3)),
        ("fcm", fcm_token("alive", 4)),
    ] {
        let (s, v) = add_device(&app, &admin, platform, &token).await;
        assert_eq!(s, StatusCode::CREATED, "{v}");
        ids.push(v["id"].as_str().unwrap().to_string());
    }
    quiet(&app, &fake).await;
    let (s, _, v) = run_test(&app, &admin).await;
    assert_eq!(s, StatusCode::OK, "{v}");
    let results = v["results"].as_array().unwrap();
    let got: Vec<_> = results
        .iter()
        .map(|r| {
            (
                r["device_id"].as_str().unwrap().to_string(),
                r["platform"].as_str().unwrap().to_string(),
                r["outcome"].as_str().unwrap().to_string(),
                r["reason"].as_str().map(str::to_string),
            )
        })
        .collect();
    assert_eq!(
        got,
        vec![
            (ids[0].clone(), "apns".into(), "delivered".into(), None),
            (
                ids[1].clone(),
                "apns".into(),
                "gone".into(),
                Some("Unregistered".into())
            ),
            (
                ids[2].clone(),
                "fcm".into(),
                "failed".into(),
                Some("UNAVAILABLE".into())
            ),
            (ids[3].clone(), "fcm".into(), "delivered".into(), None),
        ]
    );
    assert_eq!(devices_of(&app, ADMIN).await, 3);
    let hits = fake.take();
    assert_eq!(hits.len(), 4);
    assert_eq!(hits[0].headers["apns-collapse-id"], "test");
    assert_eq!(hits[0].body, apns_payload(&Kind::Test));
    assert_eq!(
        hits[3].body,
        fcm::message(&fcm_token("alive", 4), &Kind::Test)
    );

    let (app, _fake, _) = push_app_with(false, false).await;
    let admin = app.token(ADMIN);
    let (_, v) = add_device(&app, &admin, "fcm", &fcm_token("off", 1)).await;
    let (s, _, out) = run_test(&app, &admin).await;
    assert_eq!(s, StatusCode::OK, "{out}");
    assert_eq!(
        out["results"],
        json!([{
            "device_id": v["id"],
            "platform": "fcm",
            "outcome": "disabled",
            "reason": "service_disabled",
        }])
    );
}

#[tokio::test]
async fn push_test_needs_a_device_and_is_rate_limited() {
    let (app, fake, _) = push_app(true).await;
    let alice = app.token(ALICE);
    let (s, _, v) = run_test(&app, &alice).await;
    assert_eq!(
        (s, v["code"].as_str()),
        (StatusCode::CONFLICT, Some("no_push_device"))
    );
    let (s, _, v) = run_test(&app, &alice).await;
    assert_eq!(s, StatusCode::CONFLICT, "{v}");
    add_device(&app, &alice, "apns", &apns_token("a", 1)).await;
    quiet(&app, &fake).await;
    let (s, _, v) = run_test(&app, &alice).await;
    assert_eq!(s, StatusCode::OK, "{v}");
    let (s, headers, v) = run_test(&app, &alice).await;
    assert_eq!(
        (s, v["code"].as_str()),
        (StatusCode::TOO_MANY_REQUESTS, Some("rate_limited"))
    );
    let wait: u64 = headers["retry-after"].to_str().unwrap().parse().unwrap();
    assert!((1..=30).contains(&wait));
    let (s, _, _) = run_test(&app, &app.token(COORD)).await;
    assert_eq!(s, StatusCode::CONFLICT);
    app.state.clock.advance(Duration::seconds(31));
    let (s, _, v) = run_test(&app, &alice).await;
    assert_eq!(s, StatusCode::OK, "{v}");
    assert_eq!(fake.take().len(), 2);
}

#[tokio::test]
async fn push_status_reports_configuration_devices_and_last_outcomes() {
    let (app, fake, _) = push_app(true).await;
    let admin = app.token(ADMIN);
    let (s, v) = app.get("/admin/push/status", ADMIN).await;
    assert_eq!(s, StatusCode::OK, "{v}");
    assert!(v["since"].as_str().is_some());
    assert_eq!(v["accounts_with_devices"], 0);
    assert_eq!(v["apns"]["configured"], true);
    assert_eq!(v["apns"]["disabled_reason"], Value::Null);
    assert_eq!(v["apns"]["environment"], "production");
    assert_eq!(v["apns"]["topic"], "org.sauvbusard.app");
    assert_eq!(v["fcm"]["project_id"], "sauvbusard-test");
    assert_eq!(v["apns"]["last"], Value::Null);
    assert_eq!(v["fcm"]["last_failure"], Value::Null);

    let token = apns_token("a1", 1);
    add_device(&app, &admin, "apns", &token).await;
    add_device(&app, &admin, "fcm", &fcm_token("boom", 2)).await;
    quiet(&app, &fake).await;
    run_test(&app, &admin).await;
    let (_, v) = app.get("/admin/push/status", ADMIN).await;
    assert_eq!(v["accounts_with_devices"], 1);
    assert_eq!(v["apns"]["devices"], 1);
    assert_eq!(v["fcm"]["devices"], 1);
    assert_eq!(v["apns"]["last"]["kind"], "test");
    assert_eq!(v["apns"]["last"]["outcome"], "delivered");
    assert_eq!(v["apns"]["last"]["http_status"], 200);
    assert_eq!(v["apns"]["last_failure"], Value::Null);
    assert_eq!(v["fcm"]["last_failure"]["outcome"], "failed");
    assert_eq!(v["fcm"]["last_failure"]["http_status"], 503);
    assert_eq!(v["fcm"]["last_failure"]["reason"], "UNAVAILABLE");
    assert!(!v.to_string().contains(&token));

    let (s, v) = app.get("/admin/push/status", ALICE).await;
    assert_eq!(
        (s, v["code"].as_str()),
        (StatusCode::FORBIDDEN, Some("forbidden"))
    );
    let (s, _, v) = app
        .bearer(
            Method::GET,
            "/admin/push/status",
            &app.token_without_mfa(ADMIN),
            None,
        )
        .await;
    assert_eq!(
        (s, v["code"].as_str()),
        (StatusCode::FORBIDDEN, Some("mfa_enrolment_required"))
    );

    let (app, _fake, _) = push_app_with(false, false).await;
    let (_, v) = app.get("/admin/push/status", ADMIN).await;
    assert_eq!(v["apns"]["configured"], false);
    assert!(
        v["apns"]["disabled_reason"]
            .as_str()
            .unwrap()
            .contains("APNS_KEY_P8")
    );
    assert_eq!(v["fcm"]["configured"], false);
    assert_eq!(v["fcm"]["project_id"], Value::Null);
}

#[test]
fn payloads_carry_type_route_thread_and_channel() {
    let id = "01900000-0000-7000-8000-000000000999";
    let message = Kind::AdminMessage {
        id: id.into(),
        title: "Titre".into(),
        body: "Texte\nsuite".into(),
    };
    assert_eq!(
        apns_payload(&message),
        json!({
            "aps": {
                "alert": {"title": "Titre", "body": "Texte\nsuite"},
                "sound": "default",
                "thread-id": "messages",
            },
            "type": "admin_message",
            "route": format!("/messages/{id}"),
            "notification_id": id,
        })
    );
    assert_eq!(
        fcm::message("tok", &message),
        json!({"message": {
            "token": "tok",
            "notification": {"title": "Titre", "body": "Texte\nsuite"},
            "data": {"type": "admin_message", "route": format!("/messages/{id}"), "notification_id": id},
            "android": {
                "priority": "high",
                "collapse_key": id,
                "notification": {"tag": format!("message-{id}"), "channel_id": "admin_messages"},
            },
        }})
    );
    let body = "Notification de test : ce téléphone reçoit bien les notifications SauvBusard.";
    assert_eq!(
        apns_payload(&Kind::Test),
        json!({
            "aps": {
                "alert": {"title": "SauvBusard", "body": body},
                "sound": "default",
                "thread-id": "test",
            },
            "type": "test",
            "route": "/settings",
        })
    );
    assert_eq!(
        fcm::message("tok", &Kind::Test),
        json!({"message": {
            "token": "tok",
            "notification": {"title": "SauvBusard", "body": body},
            "data": {"type": "test", "route": "/settings"},
            "android": {
                "priority": "high",
                "collapse_key": "test",
                "notification": {"tag": "test", "channel_id": "admin_messages"},
            },
        }})
    );
}
