mod common;

use axum::http::{Method, StatusCode};
use common::*;
use sauvbusard_server::auth::accounts::{FactorMode, check_second_factor};
use sauvbusard_server::auth::crypto::base32_decode;
use serde_json::json;

const ATTEMPTS: usize = 8;

async fn enrolled(app: &TestApp) -> (String, Vec<u8>, Vec<String>) {
    let (_, reg) = app.register_active("concurrent_test").await;
    let id = reg["user"]["id"].as_str().unwrap().to_string();
    let token = reg["access_token"].as_str().unwrap().to_string();
    let (_, _, v) = app
        .bearer(
            Method::POST,
            "/me/2fa/setup",
            &token,
            Some(json!({"password": PASSWORD})),
        )
        .await;
    let secret = base32_decode(v["secret"].as_str().unwrap()).unwrap();
    let (s, _, v) = app
        .bearer(
            Method::POST,
            "/me/2fa/enable",
            &token,
            Some(json!({"code": app.totp(&secret, 0)})),
        )
        .await;
    assert_eq!(s, StatusCode::OK);
    let codes = v["recovery_codes"]
        .as_array()
        .unwrap()
        .iter()
        .map(|c| c.as_str().unwrap().to_string())
        .collect();
    (id, secret, codes)
}

async fn race(app: &TestApp, id: &str, code: &str, immediate: bool) -> usize {
    let mut tasks = Vec::new();
    for _ in 0..ATTEMPTS {
        let state = app.state.clone();
        let (id, code) = (id.to_string(), code.to_string());
        tasks.push(tokio::spawn(async move {
            let mut tx = if immediate {
                state.pool.begin_with("BEGIN IMMEDIATE").await?
            } else {
                state.pool.begin().await?
            };
            let ok = check_second_factor(&state, &mut tx, &id, &code, FactorMode::Login).await;
            match ok {
                Ok(ok) => {
                    tx.commit().await?;
                    Ok(ok)
                }
                Err(_) => Ok::<bool, sqlx::Error>(false),
            }
        }));
    }
    let mut wins = 0;
    for t in tasks {
        if matches!(t.await.unwrap(), Ok(true)) {
            wins += 1;
        }
    }
    wins
}

#[tokio::test]
async fn a_totp_code_is_accepted_once_under_concurrency() {
    for immediate in [true, false] {
        let app = TestApp::seeded().await;
        let (id, secret, _) = enrolled(&app).await;
        app.state.clock.advance(chrono::Duration::seconds(60));
        let code = app.totp(&secret, 0);
        assert_eq!(race(&app, &id, &code, immediate).await, 1);
        assert_eq!(race(&app, &id, &app.totp(&secret, 1), immediate).await, 1);
    }
}

#[tokio::test]
async fn a_recovery_code_is_consumed_once_under_concurrency() {
    for immediate in [true, false] {
        let app = TestApp::seeded().await;
        let (id, _, codes) = enrolled(&app).await;
        assert_eq!(race(&app, &id, &codes[0], immediate).await, 1);
        assert_eq!(
            app.count(&format!(
                "SELECT COUNT(*) FROM recovery_codes WHERE user_id = '{id}' AND used_at IS NOT NULL"
            ))
            .await,
            1
        );
    }
}
