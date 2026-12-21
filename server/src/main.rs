use clap::Parser;
use sauvbusard_server::config::Cli;
use tracing_subscriber::EnvFilter;

#[tokio::main]
async fn main() {
    tracing_subscriber::fmt()
        .with_env_filter(
            EnvFilter::try_from_default_env().unwrap_or_else(|_| EnvFilter::new("info")),
        )
        .init();
    if let Err(e) = sauvbusard_server::cli::run(Cli::parse()).await {
        eprintln!("error: {e}");
        std::process::exit(1);
    }
}
