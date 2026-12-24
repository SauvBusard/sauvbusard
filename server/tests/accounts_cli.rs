mod common;

use axum::http::{Method, StatusCode};
use clap::Parser;
use common::*;
use sauvbusard_server::config::Cli;
use sauvbusard_server::{cli, seed};
use serde_json::json;

async fn run(app: &TestApp, extra: &[&str]) -> Result<(), String> {
    let db = format!("sqlite://{}/test.db", app.dir.path().display());
    let photos = format!("{}/photos", app.dir.path().display());
    let mut args = vec![
        "sauvbusard-server",
        "--database-url",
        &db,
        "--photo-dir",
        &photos,
        "--account-secrets-key",
        ACCOUNT_KEY,
    ];
    args.extend_from_slice(extra);
    cli::run(Cli::try_parse_from(args).expect("args"))
        .await
        .map_err(|e| e.to_string())
}

#[tokio::test]
async fn create_admin_makes_an_active_admin_with_recovery_codes() {
    let app = TestApp::new().await;
    run(
        &app,
        &[
            "create-admin",
            "--pseudonym",
            "premier_admin",
            "--password",
            "premier-mot-de-passe-1",
        ],
    )
    .await
    .unwrap();
    let row: (String, String, i64) = sqlx::query_as(
        "SELECT role, status, (SELECT COUNT(*) FROM recovery_codes WHERE user_id = users.id) FROM users WHERE pseudonym = 'premier_admin'",
    )
    .fetch_one(&app.state.pool)
    .await
    .unwrap();
    assert_eq!(row, ("admin".into(), "active".into(), 10));
    let (s, _, v) = app.login("PREMIER_ADMIN", "premier-mot-de-passe-1").await;
    assert_eq!(s, StatusCode::OK);
    assert_eq!(v["user"]["role"], "admin");
    assert_eq!(v["user"]["mfa_session"], false);
    let (s, _, v) = app
        .bearer(
            Method::GET,
            "/admin/audit",
            v["access_token"].as_str().unwrap(),
            None,
        )
        .await;
    assert_eq!(
        (s, v["code"].as_str()),
        (StatusCode::FORBIDDEN, Some("mfa_enrolment_required"))
    );
    let actor: String = sqlx::query_scalar("SELECT actor_id FROM admin_events")
        .fetch_one(&app.state.pool)
        .await
        .unwrap();
    assert_eq!(actor, "cli");

    assert!(
        run(
            &app,
            &[
                "create-admin",
                "--pseudonym",
                "premier_admin",
                "--password",
                "premier-mot-de-passe-1"
            ]
        )
        .await
        .is_err()
    );
    assert!(
        run(
            &app,
            &[
                "create-admin",
                "--pseudonym",
                "court",
                "--password",
                "short"
            ]
        )
        .await
        .is_err()
    );
}

#[test]
fn password_argument_and_stdin_flag_are_exclusive() {
    let ok = Cli::try_parse_from([
        "s",
        "create-admin",
        "--pseudonym",
        "abc",
        "--password-stdin",
    ]);
    assert!(ok.is_ok());
    let both = Cli::try_parse_from([
        "s",
        "create-admin",
        "--pseudonym",
        "abc",
        "--password",
        "x",
        "--password-stdin",
    ]);
    assert!(both.is_err());
    assert!(Cli::try_parse_from(["s", "create-admin", "--pseudonym", "abc"]).is_err());
}

#[tokio::test]
async fn reset_password_and_reset_2fa_commands_write_cli_events() {
    let app = TestApp::seeded().await;
    run(&app, &["reset-password", "--pseudonym", "alice_test"])
        .await
        .unwrap();
    let (issuer,): (String,) =
        sqlx::query_as("SELECT issued_by FROM reset_codes WHERE user_id = ?")
            .bind(ALICE)
            .fetch_one(&app.state.pool)
            .await
            .unwrap();
    assert_eq!(issuer, "cli");
    assert!(
        run(&app, &["reset-password", "--pseudonym", "inconnu_test"])
            .await
            .is_err()
    );

    let (_, _, login) = app.login("admin_test", PASSWORD).await;
    assert_eq!(login["mfa_required"], true);
    run(&app, &["reset-2fa", "--pseudonym", "admin_test"])
        .await
        .unwrap();
    let (s, _, v) = app.login("admin_test", PASSWORD).await;
    assert_eq!(s, StatusCode::OK);
    assert!(v.get("mfa_required").is_none());
    let actions: Vec<String> = sqlx::query_scalar(
        "SELECT action FROM admin_events WHERE actor_id = 'cli' ORDER BY at, rowid",
    )
    .fetch_all(&app.state.pool)
    .await
    .unwrap();
    assert_eq!(actions, ["reset_code_issued", "mfa_reset"]);
}

#[tokio::test]
async fn seed_accepts_status_totp_and_recovery_codes() {
    let app = TestApp::new().await;
    let doc = json!({"users": [
        {"id": uid(1), "pseudonym": "attente_seed", "password": PASSWORD, "status": "pending", "registration_note": "note fictive"},
        {"id": uid(4), "pseudonym": "refuse_seed", "password": PASSWORD, "status": "rejected", "status_reason": "Compte de test refusé"},
        {"id": uid(2), "pseudonym": "totp_seed", "password": PASSWORD, "role": "data_manager", "totp_secret": "GEZDGNBVGY3TQOJQGEZDGNBVGY3TQOJQ", "recovery_codes": ["abcd-efgh-ijkl"]},
        {"id": uid(3), "pseudonym": "ancien_seed", "password": PASSWORD, "created_at": "2025-01-01T00:00:00Z"},
    ]});
    seed::run(&app.state, &doc).await.unwrap();
    let (_, _, v) = app.login("attente_seed", PASSWORD).await;
    assert_eq!(v["user"]["status"], "pending");
    let reason: Option<String> = sqlx::query_scalar("SELECT status_reason FROM users WHERE id = ?")
        .bind(uid(4))
        .fetch_one(&app.state.pool)
        .await
        .unwrap();
    assert_eq!(reason.as_deref(), Some("Compte de test refusé"));
    let (s, _, v) = app.login("totp_seed", PASSWORD).await;
    assert_eq!(
        (s, v["mfa_required"].clone()),
        (StatusCode::OK, json!(true))
    );
    let (s, _, v) = app
        .anon(
            Method::POST,
            "/auth/login/mfa",
            Some(json!({"mfa_token": v["mfa_token"], "code": app.totp(TOTP_SECRET, 0)})),
        )
        .await;
    assert_eq!(s, StatusCode::OK);
    assert_eq!(v["user"]["recovery_codes_remaining"], 1);
    let (s, _, _) = app
        .anon(
            Method::POST,
            "/auth/recover",
            Some(json!({"login": "totp_seed", "code": "ABCD-EFGH-IJKL", "new_password": "seeded-new-password-1"})),
        )
        .await;
    assert_eq!(s, StatusCode::OK);
    let created: String = sqlx::query_scalar("SELECT created_at FROM users WHERE id = ?")
        .bind(uid(3))
        .fetch_one(&app.state.pool)
        .await
        .unwrap();
    assert!(created.starts_with("2025-01-01"));
}
