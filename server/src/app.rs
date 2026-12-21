use crate::auth::crypto::AccountKeys;
use crate::auth::limiter::RateLimiter;
use crate::auth::mfa::Challenges;
use crate::clock::Clock;
use crate::config::Config;
use crate::photos::PhotoStore;
use chrono::{DateTime, Utc};
use serde_json::Value;
use sqlx::SqlitePool;
use std::sync::{Arc, Mutex};

pub type BackupCache = Mutex<Option<(std::time::Instant, Option<DateTime<Utc>>)>>;

#[derive(Clone)]
pub struct AppState {
    pub pool: SqlitePool,
    pub config: Arc<Config>,
    pub photos: Arc<dyn PhotoStore>,
    pub reference: Arc<Value>,
    pub limiter: Arc<RateLimiter>,
    pub clock: Arc<Clock>,
    pub keys: Option<Arc<AccountKeys>>,
    pub challenges: Arc<Challenges>,
    pub started_at: DateTime<Utc>,
    pub backup_cache: Arc<BackupCache>,
}

impl AppState {
    pub fn new(pool: SqlitePool, config: Config, photos: Arc<dyn PhotoStore>) -> Self {
        let reference = crate::routes::system::build_reference(&config);
        let keys = config
            .account_secrets_key
            .as_deref()
            .and_then(|k| AccountKeys::from_base64(k).ok())
            .map(Arc::new);
        Self {
            pool,
            config: Arc::new(config),
            photos,
            reference: Arc::new(reference),
            limiter: Arc::new(RateLimiter::new()),
            clock: Arc::new(Clock::default()),
            keys,
            challenges: Arc::new(Challenges::default()),
            started_at: Utc::now(),
            backup_cache: Arc::new(Mutex::new(None)),
        }
    }

    pub fn blur_grid(&self) -> f64 {
        f64::from(self.config.blur_grid_m)
    }
}
