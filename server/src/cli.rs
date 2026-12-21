use crate::app::AppState;
use crate::auth::{password, valid_email, valid_password, valid_pseudonym};
use crate::config::{Cli, Command, Config};
use crate::{db, photos, retention, routes, seed, snapshot};
use std::error::Error;
use std::net::SocketAddr;
use tokio::io::{AsyncReadExt, AsyncWriteExt};

type BoxResult = Result<(), Box<dyn Error>>;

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
            println!("{}", seed::run(&state, &doc).await?);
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
            email,
            pseudonym,
            password: pwd,
        } => {
            if !valid_email(&email) || !valid_pseudonym(&pseudonym) || !valid_password(&pwd) {
                return Err("invalid email, pseudonym or password".into());
            }
            let pool = db::connect(&config.database_url).await?;
            db::migrate(&pool).await?;
            let hash = password::hash(pwd).await?;
            let id = uuid::Uuid::now_v7().to_string();
            let now = crate::domain::time::now();
            let mut tx = pool.begin_with("BEGIN IMMEDIATE").await?;
            sqlx::query(
                "INSERT INTO users (id, email, pseudonym, password_hash, role, locale, created_at, updated_at, last_seen_at)
                 VALUES (?1, ?2, ?3, ?4, 'admin', 'fr', ?5, ?5, ?5)",
            )
            .bind(&id)
            .bind(&email)
            .bind(&pseudonym)
            .bind(hash)
            .bind(&now)
            .execute(&mut *tx)
            .await?;
            crate::auth::record_consent(&mut tx, &id, &config.privacy_policy_version).await?;
            tx.commit().await?;
            println!("admin created: {id}");
            Ok(())
        }
        Command::Purge => {
            let pool = db::connect(&config.database_url).await?;
            let store = photos::from_config(&config)?;
            let report = retention::purge(&pool, store.as_ref()).await?;
            println!("purge done: {report:?}");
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
    snapshot::spawn_scheduler(state.clone());
    retention::spawn_daily(state.clone());
    let app = routes::app(state);
    let listener = tokio::net::TcpListener::bind(&addr).await?;
    tracing::info!(%addr, "listening");
    axum::serve(
        listener,
        app.into_make_service_with_connect_info::<SocketAddr>(),
    )
    .with_graceful_shutdown(async {
        let _ = tokio::signal::ctrl_c().await;
    })
    .await?;
    Ok(())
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
