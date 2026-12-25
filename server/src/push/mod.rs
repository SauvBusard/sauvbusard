pub mod apns;
pub mod fcm;

use crate::config::Config;
use crate::domain::time;
use apns::Apns;
use chrono::{DateTime, Duration, Utc};
use fcm::Fcm;
use serde_json::{Value, json};
use sqlx::{Row, SqliteConnection, SqlitePool};
use std::collections::HashMap;
use std::sync::Mutex;
use tokio::task::JoinHandle;

pub const MAX_DEVICES: i64 = 10;
pub const COALESCE: Duration = Duration::seconds(60);
pub const TEST_WINDOW: Duration = Duration::seconds(30);
pub const TITLE: &str = "SauvBusard";
pub const ROUTE: &str = "/admin/accounts?status=pending";
pub const TEST_ROUTE: &str = "/settings";
pub const TEST_BODY: &str =
    "Notification de test : ce téléphone reçoit bien les notifications SauvBusard.";
pub const KINDS: [&str; 2] = ["registrations", "messages"];

pub const MESSAGES_ENABLED: &str = "NOT EXISTS (SELECT 1 FROM notification_preferences p WHERE p.account_id = d.account_id AND p.kind = 'messages' AND p.enabled = 0)";

pub enum Kind {
    RegistrationPending {
        pending: i64,
    },
    AdminMessage {
        id: String,
        title: String,
        body: String,
    },
    Test,
}

impl Kind {
    fn label(&self) -> &'static str {
        match self {
            Kind::RegistrationPending { .. } => "registration_pending",
            Kind::AdminMessage { .. } => "admin_message",
            Kind::Test => "test",
        }
    }

    fn collapse_id(&self) -> String {
        match self {
            Kind::RegistrationPending { .. } => "registrations".to_string(),
            Kind::AdminMessage { id, .. } => id.clone(),
            Kind::Test => "test".to_string(),
        }
    }
}

#[derive(Clone, Copy, PartialEq, Eq, Debug)]
pub enum Outcome {
    Delivered,
    Gone,
    Failed,
}

impl Outcome {
    pub fn as_str(self) -> &'static str {
        match self {
            Outcome::Delivered => "delivered",
            Outcome::Gone => "gone",
            Outcome::Failed => "failed",
        }
    }
}

#[derive(Clone, Debug)]
pub struct Sent {
    pub outcome: Outcome,
    pub http_status: Option<u16>,
    pub reason: Option<String>,
}

impl Sent {
    pub fn delivered(status: u16) -> Sent {
        Sent {
            outcome: Outcome::Delivered,
            http_status: Some(status),
            reason: None,
        }
    }

    pub fn gone(status: u16, reason: Option<String>) -> Sent {
        Sent {
            outcome: Outcome::Gone,
            http_status: Some(status),
            reason,
        }
    }

    pub fn refused(status: u16, reason: Option<String>) -> Sent {
        Sent {
            outcome: Outcome::Failed,
            http_status: Some(status),
            reason,
        }
    }

    pub fn failed(status: Option<u16>, reason: &str) -> Sent {
        Sent {
            outcome: Outcome::Failed,
            http_status: status,
            reason: Some(reason.to_string()),
        }
    }
}

#[derive(Clone, Debug)]
pub struct Delivery {
    pub at: DateTime<Utc>,
    pub kind: &'static str,
    pub outcome: Outcome,
    pub http_status: Option<u16>,
    pub reason: Option<String>,
}

#[derive(Clone, Default)]
pub struct ServiceLog {
    pub last: Option<Delivery>,
    pub last_failure: Option<Delivery>,
}

pub struct ServiceStatus {
    pub configured: bool,
    pub disabled_reason: Option<String>,
    pub log: ServiceLog,
}

pub struct TestResult {
    pub device_id: String,
    pub platform: String,
    pub outcome: &'static str,
    pub reason: Option<String>,
}

struct Device {
    id: String,
    platform: String,
    token: String,
}

pub struct Push {
    apns: Option<Apns>,
    fcm: Option<Fcm>,
    project_id: Option<String>,
    last_sent: Mutex<HashMap<String, DateTime<Utc>>>,
    last_test: Mutex<HashMap<String, DateTime<Utc>>>,
    logs: Mutex<HashMap<&'static str, ServiceLog>>,
    tasks: Mutex<Vec<JoinHandle<()>>>,
    disabled: Vec<(&'static str, String)>,
}

pub fn alert_body(pending: i64) -> String {
    format!("Nouvelle demande d'inscription : {pending} en attente")
}

pub fn message_route(id: &str) -> String {
    format!("/messages/{id}")
}

pub fn apns_payload(kind: &Kind) -> Value {
    match kind {
        Kind::RegistrationPending { pending } => json!({
            "aps": {
                "alert": { "title": TITLE, "body": alert_body(*pending) },
                "sound": "default",
                "thread-id": "registrations",
            },
            "route": ROUTE,
            "type": "registration_pending",
            "pending": pending,
        }),
        Kind::AdminMessage { id, title, body } => json!({
            "aps": {
                "alert": { "title": title, "body": body },
                "sound": "default",
                "thread-id": "messages",
            },
            "type": "admin_message",
            "route": message_route(id),
            "notification_id": id,
        }),
        Kind::Test => json!({
            "aps": {
                "alert": { "title": TITLE, "body": TEST_BODY },
                "sound": "default",
                "thread-id": "test",
            },
            "type": "test",
            "route": TEST_ROUTE,
        }),
    }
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

pub async fn mark_interrupted(pool: &SqlitePool) -> Result<u64, sqlx::Error> {
    Ok(sqlx::query(
        "UPDATE admin_notifications SET status = 'interrupted' WHERE status = 'sending'",
    )
    .execute(pool)
    .await?
    .rows_affected())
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
        let project_id = config
            .fcm_service_account_json
            .as_deref()
            .and_then(fcm::parse_service_account)
            .map(|a| a.project_id);
        Push {
            apns,
            fcm,
            project_id,
            last_sent: Mutex::new(HashMap::new()),
            last_test: Mutex::new(HashMap::new()),
            logs: Mutex::new(HashMap::new()),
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

    pub fn project_id(&self) -> Option<&str> {
        self.project_id.as_deref()
    }

    pub fn service_status(&self, platform: &'static str) -> ServiceStatus {
        let (name, configured) = match platform {
            "apns" => ("APNs", self.apns.is_some()),
            _ => ("FCM", self.fcm.is_some()),
        };
        let disabled_reason = self
            .disabled
            .iter()
            .find(|(service, _)| *service == name)
            .map(|(_, reason)| reason.clone());
        let log = self
            .logs
            .lock()
            .unwrap_or_else(|e| e.into_inner())
            .get(platform)
            .cloned()
            .unwrap_or_default();
        ServiceStatus {
            configured,
            disabled_reason,
            log,
        }
    }

    fn track(&self, handle: JoinHandle<()>) {
        let mut tasks = self.tasks.lock().unwrap_or_else(|e| e.into_inner());
        tasks.retain(|t| !t.is_finished());
        tasks.push(handle);
    }

    pub fn spawn_registration_pending(
        self: &std::sync::Arc<Self>,
        pool: SqlitePool,
        now: DateTime<Utc>,
    ) {
        let push = self.clone();
        self.track(tokio::spawn(async move {
            if let Err(e) = push.notify_pending(&pool, now).await {
                tracing::warn!(error = %e, "registration push not sent");
            }
        }));
    }

    pub fn spawn_admin_message(
        self: &std::sync::Arc<Self>,
        pool: SqlitePool,
        id: String,
        now: DateTime<Utc>,
    ) {
        let push = self.clone();
        self.track(tokio::spawn(async move {
            if let Err(e) = push.notify_message(&pool, &id, now).await {
                tracing::warn!(error = %e, "admin message push interrupted");
            }
        }));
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

    fn release(&self, device: &str) {
        self.last_sent
            .lock()
            .unwrap_or_else(|e| e.into_inner())
            .remove(device);
    }

    pub fn claim_test(&self, account: &str, now: DateTime<Utc>) -> Result<(), u64> {
        let mut seen = self.last_test.lock().unwrap_or_else(|e| e.into_inner());
        seen.retain(|_, at| now - *at < TEST_WINDOW);
        if let Some(at) = seen.get(account) {
            let wait = (*at + TEST_WINDOW - now).num_seconds().max(0) as u64 + 1;
            return Err(wait);
        }
        seen.insert(account.to_string(), now);
        Ok(())
    }

    fn record(&self, platform: &str, kind: &Kind, sent: &Sent, now: DateTime<Utc>) {
        let key = if platform == "apns" { "apns" } else { "fcm" };
        let delivery = Delivery {
            at: now,
            kind: kind.label(),
            outcome: sent.outcome,
            http_status: sent.http_status,
            reason: sent.reason.clone(),
        };
        let mut logs = self.logs.lock().unwrap_or_else(|e| e.into_inner());
        let log = logs.entry(key).or_default();
        if sent.outcome != Outcome::Delivered {
            log.last_failure = Some(delivery.clone());
        }
        log.last = Some(delivery);
    }

    fn enabled(&self, platform: &str) -> bool {
        match platform {
            "apns" => self.apns.is_some(),
            "fcm" => self.fcm.is_some(),
            _ => false,
        }
    }

    async fn send_one(&self, device: &Device, kind: &Kind) -> Option<Sent> {
        match device.platform.as_str() {
            "apns" => {
                let apns = self.apns.as_ref()?;
                Some(
                    apns.send(&device.token, &apns_payload(kind), &kind.collapse_id())
                        .await,
                )
            }
            "fcm" => {
                let fcm = self.fcm.as_ref()?;
                Some(fcm.send(&fcm::message(&device.token, kind)).await)
            }
            _ => None,
        }
    }

    async fn settle(
        &self,
        pool: &SqlitePool,
        device: &Device,
        kind: &Kind,
        sent: &Sent,
        now: DateTime<Utc>,
    ) -> Result<(), sqlx::Error> {
        self.record(&device.platform, kind, sent, now);
        match sent.outcome {
            Outcome::Delivered => {
                sqlx::query("UPDATE push_devices SET last_used_at = ? WHERE id = ?")
                    .bind(time::fmt(now))
                    .bind(&device.id)
                    .execute(pool)
                    .await?;
            }
            Outcome::Gone => {
                tracing::info!(device = %device.id, platform = %device.platform, "push device rejected by the push service, removed");
                sqlx::query("DELETE FROM push_devices WHERE id = ?")
                    .bind(&device.id)
                    .execute(pool)
                    .await?;
            }
            Outcome::Failed => {
                tracing::warn!(device = %device.id, platform = %device.platform, "push delivery failed");
            }
        }
        Ok(())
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
               AND NOT EXISTS (SELECT 1 FROM notification_preferences p WHERE p.account_id = u.id AND p.kind = 'registrations' AND p.enabled = 0)
             ORDER BY d.created_at, d.id",
        )
        .fetch_all(pool)
        .await?;
        let kind = Kind::RegistrationPending { pending };
        for row in devices {
            let device = Device {
                id: row.get("id"),
                platform: row.get("platform"),
                token: row.get("token"),
            };
            if !self.enabled(&device.platform) || !self.claim(&device.id, now) {
                continue;
            }
            let Some(sent) = self.send_one(&device, &kind).await else {
                self.release(&device.id);
                continue;
            };
            if sent.outcome != Outcome::Delivered {
                self.release(&device.id);
            }
            self.settle(pool, &device, &kind, &sent, now).await?;
        }
        Ok(())
    }

    async fn notify_message(
        &self,
        pool: &SqlitePool,
        id: &str,
        now: DateTime<Utc>,
    ) -> Result<(), sqlx::Error> {
        let Some(row) = sqlx::query(
            "SELECT title, body FROM admin_notifications WHERE id = ? AND status = 'sending'",
        )
        .bind(id)
        .fetch_optional(pool)
        .await?
        else {
            return Ok(());
        };
        let kind = Kind::AdminMessage {
            id: id.to_string(),
            title: row.get("title"),
            body: row.get("body"),
        };
        let devices = sqlx::query(sqlx::AssertSqlSafe(format!(
            "SELECT d.id, d.platform, d.token FROM push_devices d
             JOIN admin_notification_recipients r ON r.account_id = d.account_id
             WHERE r.notification_id = ? AND {MESSAGES_ENABLED}
             ORDER BY d.created_at, d.id"
        )))
        .bind(id)
        .fetch_all(pool)
        .await?;
        sqlx::query("UPDATE admin_notifications SET devices_targeted = ? WHERE id = ?")
            .bind(devices.len() as i64)
            .bind(id)
            .execute(pool)
            .await?;
        let (mut delivered, mut failed) = (0_i64, 0_i64);
        for row in devices {
            let device = Device {
                id: row.get("id"),
                platform: row.get("platform"),
                token: row.get("token"),
            };
            match self.send_one(&device, &kind).await {
                Some(sent) => {
                    self.settle(pool, &device, &kind, &sent, now).await?;
                    if sent.outcome == Outcome::Delivered {
                        delivered += 1;
                    } else {
                        failed += 1;
                    }
                }
                None => failed += 1,
            }
            sqlx::query(
                "UPDATE admin_notifications SET devices_delivered = ?, devices_failed = ? WHERE id = ?",
            )
            .bind(delivered)
            .bind(failed)
            .bind(id)
            .execute(pool)
            .await?;
        }
        sqlx::query(
            "UPDATE admin_notifications SET status = 'sent', completed_at = ? WHERE id = ?",
        )
        .bind(time::fmt(now))
        .bind(id)
        .execute(pool)
        .await?;
        Ok(())
    }

    pub async fn send_test(
        &self,
        pool: &SqlitePool,
        account: &str,
        now: DateTime<Utc>,
    ) -> Result<Vec<TestResult>, sqlx::Error> {
        let rows = sqlx::query(
            "SELECT id, platform, token FROM push_devices WHERE account_id = ? ORDER BY created_at, id",
        )
        .bind(account)
        .fetch_all(pool)
        .await?;
        let kind = Kind::Test;
        let mut results = Vec::new();
        for row in rows {
            let device = Device {
                id: row.get("id"),
                platform: row.get("platform"),
                token: row.get("token"),
            };
            let (outcome, reason) = match self.send_one(&device, &kind).await {
                Some(sent) => {
                    self.settle(pool, &device, &kind, &sent, now).await?;
                    (sent.outcome.as_str(), sent.reason)
                }
                None => ("disabled", Some("service_disabled".to_string())),
            };
            results.push(TestResult {
                device_id: device.id,
                platform: device.platform,
                outcome,
                reason,
            });
        }
        Ok(results)
    }
}
