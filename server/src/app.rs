use crate::auth::client_ip::ClientIpPolicy;
use crate::auth::crypto::AccountKeys;
use crate::auth::limiter::RateLimiter;
use crate::auth::mfa::Challenges;
use crate::clock::Clock;
use crate::config::Config;
use crate::media::sign::UrlSigner;
use crate::photos::PhotoStore;
use crate::push::Push;
use chrono::{DateTime, Utc};
use serde_json::Value;
use sqlx::SqlitePool;
use std::collections::HashMap;
use std::sync::{Arc, Mutex};
use tokio::sync::Semaphore;

pub type FinalizeGates = Mutex<HashMap<String, Arc<tokio::sync::Mutex<()>>>>;

#[derive(Default)]
pub struct BackupState {
    pub fetched_at: Option<std::time::Instant>,
    pub sample: Option<(f64, f64)>,
    pub last_ok: Option<DateTime<Utc>>,
}

pub type BackupCache = Mutex<BackupState>;

#[derive(Clone)]
pub struct AppState {
    pub pool: SqlitePool,
    pub config: Arc<Config>,
    pub photos: Arc<dyn PhotoStore>,
    pub reference: Arc<Value>,
    pub limiter: Arc<RateLimiter>,
    pub client_ip_policy: Arc<ClientIpPolicy>,
    pub clock: Arc<Clock>,
    pub keys: Option<Arc<AccountKeys>>,
    pub challenges: Arc<Challenges>,
    pub started_at: DateTime<Utc>,
    pub backup_cache: Arc<BackupCache>,
    pub signer: Arc<UrlSigner>,
    pub video_slots: Arc<Semaphore>,
    pub finalize_gates: Arc<FinalizeGates>,
    pub push: Arc<Push>,
    pub national_template: &'static [u8],
}

impl AppState {
    pub fn new(pool: SqlitePool, config: Config, photos: Arc<dyn PhotoStore>) -> Self {
        let reference = crate::routes::system::build_reference(&config);
        let keys = config
            .account_secrets_key
            .as_deref()
            .and_then(|k| AccountKeys::from_base64(k).ok())
            .map(Arc::new);
        let client_ip_policy = Arc::new(ClientIpPolicy::lenient(
            &config.trusted_proxies,
            config.client_ip_header.as_deref(),
        ));
        let clock = Arc::new(Clock::default());
        let signer = Arc::new(UrlSigner::new(
            config.jwt_secret_bytes(),
            config.media_url_ttl_s,
            clock.clone(),
        ));
        let push = Arc::new(Push::from_config(&config));
        Self {
            pool,
            config: Arc::new(config),
            photos,
            reference: Arc::new(reference),
            limiter: Arc::new(RateLimiter::new()),
            client_ip_policy,
            clock,
            keys,
            challenges: Arc::new(Challenges::default()),
            started_at: Utc::now(),
            backup_cache: Arc::new(Mutex::new(BackupState::default())),
            signer,
            video_slots: Arc::new(Semaphore::new(2)),
            finalize_gates: Arc::new(Mutex::new(HashMap::new())),
            push,
            national_template: crate::exports::national::TEMPLATE,
        }
    }

    pub fn finalize_gate(&self, id: &str) -> Arc<tokio::sync::Mutex<()>> {
        self.finalize_gates
            .lock()
            .unwrap_or_else(|e| e.into_inner())
            .entry(id.to_string())
            .or_default()
            .clone()
    }

    pub fn release_finalize_gate(&self, id: &str, gate: Arc<tokio::sync::Mutex<()>>) {
        let mut gates = self
            .finalize_gates
            .lock()
            .unwrap_or_else(|e| e.into_inner());
        if Arc::strong_count(&gate) == 2 {
            gates.remove(id);
        }
    }
}
