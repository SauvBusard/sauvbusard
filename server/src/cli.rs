use crate::app::AppState;
use crate::auth::{accounts, password, valid_password, valid_pseudonym};
use crate::config::{Cli, Command, Config};
use crate::{db, photos, retention, routes, seed, snapshot};
use std::error::Error;
use std::future::Future;
use std::net::SocketAddr;
use std::time::Duration;
use tokio::io::{AsyncReadExt, AsyncWriteExt};

type BoxResult = Result<(), Box<dyn Error>>;

const CLI_ACTOR: &str = "cli";

async fn cli_state(config: Config) -> Result<AppState, Box<dyn Error>> {
    let pool = db::connect(&config.database_url).await?;
    db::migrate(&pool).await?;
    let store = photos::from_config(&config)?;
    Ok(AppState::new(pool, config, store))
}

async fn user_id(state: &AppState, pseudonym: &str) -> Result<String, Box<dyn Error>> {
    sqlx::query_scalar("SELECT id FROM users WHERE pseudonym = ?")
        .bind(pseudonym)
        .fetch_optional(&state.pool)
        .await?
        .ok_or_else(|| "unknown pseudonym".into())
}

pub async fn run(cli: Cli) -> BoxResult {
    let command = cli.command.unwrap_or(Command::Serve);
    let config = cli.config;
    match command {
        Command::Serve => serve(config).await,
        Command::Migrate => {
            let pool = db::connect(&config.database_url).await?;
            db::migrate(&pool).await?;
            println!("migrations applied");
            Ok(())
        }
        Command::Seed { file } => {
            let pool = db::connect(&config.database_url).await?;
            db::migrate(&pool).await?;
            let doc: serde_json::Value = serde_json::from_slice(&std::fs::read(&file)?)?;
            let store = photos::from_config(&config)?;
            let state = AppState::new(pool, config, store);
            println!(
                "{}",
                seed::run_in(
                    &state,
                    &doc,
                    file.parent().unwrap_or(std::path::Path::new("."))
                )
                .await?
            );
            Ok(())
        }
        Command::Snapshot { out } => {
            let pool = db::connect(&config.database_url).await?;
            let manifest = snapshot::generate(&pool, &config, &out).await?;
            println!(
                "snapshot written: {} files",
                manifest["files"].as_array().map_or(0, Vec::len)
            );
            Ok(())
        }
        Command::CreateAdmin {
            pseudonym,
            password: pwd,
            password_stdin,
        } => {
            config.validate_account_settings()?;
            let pwd = if password_stdin {
                let line = std::io::read_to_string(std::io::stdin())?;
                line.trim_end_matches(['\r', '\n']).to_string()
            } else {
                pwd.unwrap_or_default()
            };
            if !valid_pseudonym(&pseudonym) || !valid_password(&pwd) {
                return Err("invalid pseudonym or password".into());
            }
            let state = cli_state(config).await?;
            let hash = password::hash(pwd).await?;
            let id = uuid::Uuid::now_v7().to_string();
            let now = state.clock.stamp();
            let mut tx = state.pool.begin_with("BEGIN IMMEDIATE").await?;
            if accounts::pseudonym_taken(&mut tx, &pseudonym, "").await? {
                return Err("pseudonym already taken".into());
            }
            accounts::insert_user(
                &mut tx,
                &accounts::NewUser {
                    id: &id,
                    pseudonym: &pseudonym,
                    display_name: None,
                    password_hash: &hash,
                    role: "admin",
                    status: "active",
                    registration_note: None,
                    membership_card_state: "not_required",
                    created_at: &now,
                },
            )
            .await?;
            crate::auth::record_consent(&mut tx, &id, &state.config.privacy_policy_version).await?;
            accounts::event(&mut tx, &id, "registered", None, &now).await?;
            accounts::event(&mut tx, &id, "approved", Some(CLI_ACTOR), &now).await?;
            let codes = accounts::new_recovery_codes(&state, &mut tx, &id, &now)
                .await
                .map_err(|e| e.code)?;
            accounts::admin_event(
                &mut tx,
                (CLI_ACTOR, CLI_ACTOR),
                "user_approved",
                ("user", &id),
                &serde_json::json!({ "via": "create-admin" }),
                &now,
            )
            .await?;
            tx.commit().await?;
            println!("admin created: {id}");
            println!("recovery codes (shown once):");
            for c in codes {
                println!("{c}");
            }
            Ok(())
        }
        Command::ResetPassword { pseudonym } => {
            config.validate_account_settings()?;
            let state = cli_state(config).await?;
            let id = user_id(&state, &pseudonym).await?;
            let mut tx = state.pool.begin_with("BEGIN IMMEDIATE").await?;
            let (code, _) =
                accounts::issue_reset_code(&state, &mut tx, &id, (CLI_ACTOR, CLI_ACTOR))
                    .await
                    .map_err(|e| e.code)?;
            tx.commit().await?;
            println!(
                "reset code (valid {} minutes, single use): {code}",
                accounts::RESET_CODE_TTL_MIN
            );
            Ok(())
        }
        Command::Reset2fa { pseudonym } => {
            config.validate_account_settings()?;
            let state = cli_state(config).await?;
            let id = user_id(&state, &pseudonym).await?;
            let mut tx = state.pool.begin_with("BEGIN IMMEDIATE").await?;
            accounts::reset_totp(&state, &mut tx, &id, (CLI_ACTOR, CLI_ACTOR)).await?;
            tx.commit().await?;
            println!("2FA removed, sessions revoked");
            Ok(())
        }
        Command::Purge => {
            let pool = db::connect(&config.database_url).await?;
            let store = photos::from_config(&config)?;
            let report = retention::purge(&pool, store.as_ref()).await?;
            let state = AppState::new(pool, config, store);
            let uploads = crate::media::upload::purge_abandoned(&state, state.clock.now()).await?;
            println!("purge done: {report:?}, abandoned uploads removed: {uploads}");
            Ok(())
        }
        Command::Healthcheck => healthcheck(&config).await,
    }
}

async fn serve(config: Config) -> BoxResult {
    config.validate_for_serve()?;
    if config.privacy_contact_email.is_empty() {
        tracing::warn!("PRIVACY_CONTACT_EMAIL is not set");
    }
    let pool = db::connect(&config.database_url).await?;
    db::migrate(&pool).await?;
    let store = photos::from_config(&config)?;
    let addr = config.bind_addr.clone();
    let state = AppState::new(pool, config, store);
    tracing::info!(policy = %state.client_ip_policy.describe(), "client address policy");
    state.push.log_status();
    crate::push::mark_interrupted(&state.pool).await?;
    snapshot::spawn_scheduler(state.clone());
    retention::spawn_daily(state.clone());
    let pool = state.pool.clone();
    let app = routes::app(state);
    let listener = tokio::net::TcpListener::bind(&addr).await?;
    tracing::info!(%addr, "listening");
    serve_until(listener, app, shutdown_signal(), SHUTDOWN_DRAIN).await?;
    pool.close().await;
    tracing::info!("stopped");
    Ok(())
}

pub const SHUTDOWN_DRAIN: Duration = Duration::from_secs(10);

pub async fn serve_until(
    listener: tokio::net::TcpListener,
    app: axum::Router,
    shutdown: impl Future<Output = ()> + Send + 'static,
    drain: Duration,
) -> std::io::Result<()> {
    let (stop_tx, stop_rx) = tokio::sync::oneshot::channel::<()>();
    let serving = axum::serve(
        listener,
        app.into_make_service_with_connect_info::<SocketAddr>(),
    )
    .with_graceful_shutdown(async {
        let _ = stop_rx.await;
    });
    let serving = std::future::IntoFuture::into_future(serving);
    tokio::pin!(serving);
    tokio::select! {
        r = &mut serving => r,
        () = shutdown => {
            let _ = stop_tx.send(());
            if tokio::time::timeout(drain, &mut serving).await.is_err() {
                tracing::warn!(?drain, "connections still open after the drain delay, exiting");
            }
            Ok(())
        }
    }
}

async fn shutdown_signal() {
    use tokio::signal::unix::{SignalKind, signal};
    let (Ok(mut term), Ok(mut int)) = (
        signal(SignalKind::terminate()),
        signal(SignalKind::interrupt()),
    ) else {
        return std::future::pending().await;
    };
    tokio::select! {
        _ = term.recv() => tracing::info!("SIGTERM received, draining"),
        _ = int.recv() => tracing::info!("SIGINT received, draining"),
    }
}

async fn healthcheck(config: &Config) -> BoxResult {
    let port = config.bind_addr.rsplit(':').next().unwrap_or("8787");
    let mut stream = tokio::time::timeout(
        std::time::Duration::from_secs(3),
        tokio::net::TcpStream::connect(format!("127.0.0.1:{port}")),
    )
    .await??;
    stream
        .write_all(b"GET /api/v1/health HTTP/1.1\r\nHost: localhost\r\nConnection: close\r\n\r\n")
        .await?;
    let mut buf = Vec::new();
    tokio::time::timeout(
        std::time::Duration::from_secs(3),
        stream.read_to_end(&mut buf),
    )
    .await??;
    if buf.starts_with(b"HTTP/1.1 200") {
        Ok(())
    } else {
        Err("health endpoint did not return 200".into())
    }
}
