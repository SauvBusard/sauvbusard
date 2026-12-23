pub mod apns;

use crate::config::Config;
use crate::domain::time;
use apns::{Apns, ApnsOutcome};
use chrono::{DateTime, Duration, Utc};
use reqwest::Url;
use serde_json::{Value, json};
use sqlx::{Row, SqliteConnection, SqlitePool};
use std::collections::HashMap;
use std::sync::Mutex;
use tokio::task::JoinHandle;

pub const MAX_DEVICES: i64 = 10;
pub const COALESCE: Duration = Duration::seconds(60);
const MAX_ENDPOINT: usize = 2048;
const TIMEOUT: std::time::Duration = std::time::Duration::from_secs(10);
pub const ROUTE: &str = "/admin/accounts?status=pending";

pub struct Push {
    apns: Option<Apns>,
    origins: Vec<String>,
    http: reqwest::Client,
    last_sent: Mutex<HashMap<String, DateTime<Utc>>>,
    tasks: Mutex<Vec<JoinHandle<()>>>,
    disabled_reason: Option<String>,
}

pub fn origin_of(raw: &str) -> Option<Url> {
    let url = Url::parse(raw.trim()).ok()?;
    let host = url
        .host_str()?
        .trim_start_matches('[')
        .trim_end_matches(']');
    let loopback = host == "localhost"
        || host
            .parse::<std::net::IpAddr>()
            .is_ok_and(|ip| ip.is_loopback());
    let secure = url.scheme() == "https" || (url.scheme() == "http" && loopback);
    (secure && url.username().is_empty() && url.password().is_none()).then_some(url)
}

pub fn alert_body(pending: i64) -> String {
    format!("Nouvelle demande d'inscription : {pending} en attente")
}

pub fn apns_payload(pending: i64) -> Value {
    json!({
        "aps": {
            "alert": { "title": "SauvBusard", "body": alert_body(pending) },
            "sound": "default",
            "thread-id": "registrations",
        },
        "route": ROUTE,
        "type": "registration_pending",
        "pending": pending,
    })
}

pub fn unifiedpush_payload(pending: i64) -> Value {
    json!({
        "title": "SauvBusard",
        "body": alert_body(pending),
        "route": ROUTE,
        "type": "registration_pending",
        "pending": pending,
    })
}

pub fn valid_apns_token(token: &str) -> bool {
    (64..=200).contains(&token.len()) && token.bytes().all(|b| b.is_ascii_hexdigit())
}

pub async fn remove_all(conn: &mut SqliteConnection, account_id: &str) -> Result<u64, sqlx::Error> {
    Ok(sqlx::query("DELETE FROM push_devices WHERE account_id = ?")
        .bind(account_id)
        .execute(conn)
        .await?
        .rows_affected())
}

enum Outcome {
    Delivered,
    Gone,
    Failed,
    Skipped,
}

impl Push {
    pub fn from_config(config: &Config) -> Push {
        let origins = config
            .push_unifiedpush_origins
            .iter()
            .filter(|o| !o.trim().is_empty())
            .filter_map(|o| match origin_of(o) {
                Some(u) => Some(u.origin().ascii_serialization()),
                None => {
                    tracing::error!(origin = %o, "PUSH_UNIFIEDPUSH_ORIGINS entry ignored: https origin expected");
                    None
                }
            })
            .collect();
        let (apns, disabled_reason) = match Apns::from_config(config) {
            Ok(a) => (Some(a), None),
            Err(reason) => (None, Some(reason)),
        };
        let http = reqwest::Client::builder()
            .redirect(reqwest::redirect::Policy::none())
            .timeout(TIMEOUT)
            .build()
            .expect("http client");
        Push {
            apns,
            origins,
            http,
            last_sent: Mutex::new(HashMap::new()),
            tasks: Mutex::new(Vec::new()),
            disabled_reason,
        }
    }

    pub fn log_status(&self) {
        match &self.disabled_reason {
            Some(reason) => tracing::info!(reason = %reason, "APNs push disabled"),
            None => tracing::info!("APNs push enabled"),
        }
        if self.origins.is_empty() {
            tracing::info!("UnifiedPush disabled: PUSH_UNIFIEDPUSH_ORIGINS is empty");
        }
    }

    pub fn endpoint_allowed(&self, endpoint: &str) -> bool {
        endpoint.len() <= MAX_ENDPOINT
            && origin_of(endpoint)
                .is_some_and(|u| self.origins.contains(&u.origin().ascii_serialization()))
    }

    pub fn spawn_registration_pending(
        self: &std::sync::Arc<Self>,
        pool: SqlitePool,
        now: DateTime<Utc>,
    ) {
        let push = self.clone();
        let handle = tokio::spawn(async move {
            if let Err(e) = push.notify_pending(&pool, now).await {
                tracing::warn!(error = %e, "registration push not sent");
            }
        });
        let mut tasks = self.tasks.lock().unwrap_or_else(|e| e.into_inner());
        tasks.retain(|t| !t.is_finished());
        tasks.push(handle);
    }

    pub async fn flush(&self) {
        let tasks: Vec<_> =
            std::mem::take(&mut *self.tasks.lock().unwrap_or_else(|e| e.into_inner()));
        for t in tasks {
            let _ = t.await;
        }
    }

    fn claim(&self, device: &str, now: DateTime<Utc>) -> bool {
        let mut sent = self.last_sent.lock().unwrap_or_else(|e| e.into_inner());
        sent.retain(|_, at| now - *at < COALESCE);
        if sent.contains_key(device) {
            return false;
        }
        sent.insert(device.to_string(), now);
        true
    }

    async fn notify_pending(
        &self,
        pool: &SqlitePool,
        now: DateTime<Utc>,
    ) -> Result<(), sqlx::Error> {
        let pending: i64 =
            sqlx::query_scalar("SELECT COUNT(*) FROM users WHERE status = 'pending'")
                .fetch_one(pool)
                .await?;
        let devices = sqlx::query(
            "SELECT d.id, d.platform, d.token FROM push_devices d JOIN users u ON u.id = d.account_id
             WHERE u.role = 'admin' AND u.status = 'active' AND u.deletion_due_at IS NULL
             ORDER BY d.created_at, d.id",
        )
        .fetch_all(pool)
        .await?;
        for row in devices {
            let id: String = row.get("id");
            let platform: String = row.get("platform");
            let token: String = row.get("token");
            let deliverable = match platform.as_str() {
                "apns" => self.apns.is_some(),
                _ => self.endpoint_allowed(&token),
            };
            if !deliverable || !self.claim(&id, now) {
                continue;
            }
            let outcome = match platform.as_str() {
                "apns" => self.send_apns(&token, pending).await,
                _ => self.send_unifiedpush(&token, pending).await,
            };
            match outcome {
                Outcome::Delivered => {
                    sqlx::query("UPDATE push_devices SET last_used_at = ? WHERE id = ?")
                        .bind(time::fmt(now))
                        .bind(&id)
                        .execute(pool)
                        .await?;
                }
                Outcome::Gone => {
                    tracing::info!(device = %id, platform = %platform, "push device rejected by the push service, removed");
                    sqlx::query("DELETE FROM push_devices WHERE id = ?")
                        .bind(&id)
                        .execute(pool)
                        .await?;
                }
                Outcome::Failed => {
                    tracing::warn!(device = %id, platform = %platform, "push delivery failed");
                }
                Outcome::Skipped => {}
            }
        }
        Ok(())
    }

    async fn send_apns(&self, token: &str, pending: i64) -> Outcome {
        let Some(apns) = &self.apns else {
            return Outcome::Skipped;
        };
        match apns.send(token, &apns_payload(pending)).await {
            ApnsOutcome::Delivered => Outcome::Delivered,
            ApnsOutcome::Gone => Outcome::Gone,
            ApnsOutcome::Failed => Outcome::Failed,
        }
    }

    async fn send_unifiedpush(&self, endpoint: &str, pending: i64) -> Outcome {
        let res = self
            .http
            .post(endpoint)
            .header(reqwest::header::CONTENT_TYPE, "application/json")
            .body(unifiedpush_payload(pending).to_string())
            .send()
            .await;
        match res {
            Ok(r) if r.status().is_success() => Outcome::Delivered,
            Ok(r) if matches!(r.status().as_u16(), 404 | 410) => Outcome::Gone,
            Ok(r) => {
                tracing::warn!(status = r.status().as_u16(), "UnifiedPush endpoint refused");
                Outcome::Failed
            }
            Err(e) => {
                tracing::warn!(error = %e.without_url(), "UnifiedPush endpoint unreachable");
                Outcome::Failed
            }
        }
    }
}
