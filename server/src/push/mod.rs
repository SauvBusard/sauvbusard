pub mod apns;
pub mod fcm;

use crate::config::Config;
use crate::domain::time;
use apns::{Apns, ApnsOutcome};
use chrono::{DateTime, Duration, Utc};
use fcm::{Fcm, FcmOutcome};
use serde_json::{Value, json};
use sqlx::{Row, SqliteConnection, SqlitePool};
use std::collections::HashMap;
use std::sync::Mutex;
use tokio::task::JoinHandle;

pub const MAX_DEVICES: i64 = 10;
pub const COALESCE: Duration = Duration::seconds(60);
pub const TITLE: &str = "SauvBusard";
pub const ROUTE: &str = "/admin/accounts?status=pending";

pub struct Push {
    apns: Option<Apns>,
    fcm: Option<Fcm>,
    last_sent: Mutex<HashMap<String, DateTime<Utc>>>,
    tasks: Mutex<Vec<JoinHandle<()>>>,
    disabled: Vec<(&'static str, String)>,
}

pub fn alert_body(pending: i64) -> String {
    format!("Nouvelle demande d'inscription : {pending} en attente")
}

pub fn apns_payload(pending: i64) -> Value {
    json!({
        "aps": {
            "alert": { "title": TITLE, "body": alert_body(pending) },
            "sound": "default",
            "thread-id": "registrations",
        },
        "route": ROUTE,
        "type": "registration_pending",
        "pending": pending,
    })
}

pub fn valid_apns_token(token: &str) -> bool {
    (64..=200).contains(&token.len()) && token.bytes().all(|b| b.is_ascii_hexdigit())
}

pub fn valid_fcm_token(token: &str) -> bool {
    (100..=4096).contains(&token.len())
        && token
            .bytes()
            .all(|b| b.is_ascii_alphanumeric() || matches!(b, b'_' | b':' | b'-'))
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
}

impl Push {
    pub fn from_config(config: &Config) -> Push {
        let mut disabled = Vec::new();
        let apns = Apns::from_config(config)
            .map_err(|reason| disabled.push(("APNs", reason)))
            .ok();
        let fcm = Fcm::from_config(config)
            .map_err(|reason| disabled.push(("FCM", reason)))
            .ok();
        Push {
            apns,
            fcm,
            last_sent: Mutex::new(HashMap::new()),
            tasks: Mutex::new(Vec::new()),
            disabled,
        }
    }

    pub fn log_status(&self) {
        for (service, reason) in &self.disabled {
            tracing::info!(service, reason = %reason, "push disabled");
        }
        if self.disabled.is_empty() {
            tracing::info!("push enabled for APNs and FCM");
        }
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
            let outcome = match platform.as_str() {
                "apns" => match &self.apns {
                    Some(apns) if self.claim(&id, now) => {
                        match apns.send(&token, &apns_payload(pending)).await {
                            ApnsOutcome::Delivered => Outcome::Delivered,
                            ApnsOutcome::Gone => Outcome::Gone,
                            ApnsOutcome::Failed => Outcome::Failed,
                        }
                    }
                    _ => continue,
                },
                "fcm" => match &self.fcm {
                    Some(fcm) if self.claim(&id, now) => {
                        let msg = fcm::message(&token, TITLE, &alert_body(pending), ROUTE, pending);
                        match fcm.send(&msg).await {
                            FcmOutcome::Delivered => Outcome::Delivered,
                            FcmOutcome::Gone => Outcome::Gone,
                            FcmOutcome::Failed => Outcome::Failed,
                        }
                    }
                    _ => continue,
                },
                _ => continue,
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
            }
        }
        Ok(())
    }
}
