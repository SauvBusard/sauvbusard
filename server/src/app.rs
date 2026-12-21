use crate::auth::limiter::RateLimiter;
use crate::config::Config;
use crate::photos::PhotoStore;
use serde_json::Value;
use sqlx::SqlitePool;
use std::sync::Arc;

#[derive(Clone)]
pub struct AppState {
    pub pool: SqlitePool,
    pub config: Arc<Config>,
    pub photos: Arc<dyn PhotoStore>,
    pub reference: Arc<Value>,
    pub limiter: Arc<RateLimiter>,
}

impl AppState {
    pub fn new(pool: SqlitePool, config: Config, photos: Arc<dyn PhotoStore>) -> Self {
        let reference = crate::routes::system::build_reference(&config);
        Self {
            pool,
            config: Arc::new(config),
            photos,
            reference: Arc::new(reference),
            limiter: Arc::new(RateLimiter::new()),
        }
    }

    pub fn blur_grid(&self) -> f64 {
        f64::from(self.config.blur_grid_m)
    }
}
