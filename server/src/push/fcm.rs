use super::apns::pem_der;
use super::{Kind, Sent, TEST_BODY, TITLE, alert_body, message_route};
use crate::config::Config;
use base64::Engine;
use base64::engine::general_purpose::STANDARD;
use jsonwebtoken::{Algorithm, EncodingKey, Header};
use serde::{Deserialize, Serialize};
use serde_json::Value;
use std::time::{Duration, Instant, SystemTime, UNIX_EPOCH};
use tokio::sync::Mutex;

const FCM_BASE: &str = "https://fcm.googleapis.com";
const TOKEN_URI: &str = "https://oauth2.googleapis.com/token";
pub const SCOPE: &str = "https://www.googleapis.com/auth/firebase.messaging";
const GRANT: &str = "urn%3Aietf%3Aparams%3Aoauth%3Agrant-type%3Ajwt-bearer";
const ASSERTION_TTL: u64 = 3600;
const REFRESH_MARGIN: Duration = Duration::from_secs(300);

#[derive(Deserialize)]
pub struct ServiceAccount {
    pub project_id: String,
    pub private_key_id: Option<String>,
    pub private_key: String,
    pub client_email: String,
    pub token_uri: Option<String>,
}

#[derive(Serialize)]
struct Claims<'a> {
    iss: &'a str,
    scope: &'a str,
    aud: &'a str,
    iat: u64,
    exp: u64,
}

pub struct Fcm {
    key: EncodingKey,
    key_id: Option<String>,
    client_email: String,
    audience: String,
    token_url: String,
    send_url: String,
    http: reqwest::Client,
    cached: Mutex<Option<(String, Instant)>>,
}

pub fn parse_service_account(raw: &str) -> Option<ServiceAccount> {
    let raw = raw.trim();
    let json = if raw.starts_with('{') {
        raw.to_string()
    } else {
        String::from_utf8(
            STANDARD
                .decode(raw.split_whitespace().collect::<String>())
                .ok()?,
        )
        .ok()?
    };
    serde_json::from_str(&json).ok()
}

fn der_len(bytes: &[u8]) -> Option<(usize, usize)> {
    let first = *bytes.first()?;
    if first < 0x80 {
        return Some((usize::from(first), 1));
    }
    let n = usize::from(first & 0x7f);
    if n == 0 || n > 4 || bytes.len() <= n {
        return None;
    }
    let len = bytes[1..=n]
        .iter()
        .fold(0usize, |acc, b| (acc << 8) | usize::from(*b));
    Some((len, n + 1))
}

fn der_take(bytes: &[u8], tag: u8) -> Option<(&[u8], &[u8])> {
    if *bytes.first()? != tag {
        return None;
    }
    let (len, header) = der_len(&bytes[1..])?;
    let start = 1 + header;
    let end = start.checked_add(len)?;
    Some((bytes.get(start..end)?, bytes.get(end..)?))
}

pub fn pkcs8_to_pkcs1(der: &[u8]) -> Option<Vec<u8>> {
    let (info, _) = der_take(der, 0x30)?;
    let (_, rest) = der_take(info, 0x02)?;
    let (_, rest) = der_take(rest, 0x30)?;
    let (key, _) = der_take(rest, 0x04)?;
    Some(key.to_vec())
}

pub fn sign_assertion(
    key: &EncodingKey,
    key_id: Option<&str>,
    client_email: &str,
    audience: &str,
    iat: u64,
) -> Result<String, jsonwebtoken::errors::Error> {
    let mut header = Header::new(Algorithm::RS256);
    header.kid = key_id.map(str::to_string);
    let claims = Claims {
        iss: client_email,
        scope: SCOPE,
        aud: audience,
        iat,
        exp: iat + ASSERTION_TTL,
    };
    jsonwebtoken::encode(&header, &claims, key)
}

fn registration_message(token: &str, pending: i64) -> Value {
    serde_json::json!({
        "message": {
            "token": token,
            "notification": { "title": TITLE, "body": alert_body(pending) },
            "data": {
                "route": super::ROUTE,
                "type": "registration_pending",
                "pending": pending.to_string(),
            },
            "android": {
                "priority": "high",
                "collapse_key": "registrations",
                "notification": { "tag": "registrations", "channel_id": "admin_registrations" },
            },
        }
    })
}

fn admin_message(token: &str, id: &str, title: &str, body: &str) -> Value {
    serde_json::json!({
        "message": {
            "token": token,
            "notification": { "title": title, "body": body },
            "data": {
                "type": "admin_message",
                "route": message_route(id),
                "notification_id": id,
            },
            "android": {
                "priority": "high",
                "collapse_key": id,
                "notification": { "tag": format!("message-{id}"), "channel_id": "admin_messages" },
            },
        }
    })
}

fn test_message(token: &str) -> Value {
    serde_json::json!({
        "message": {
            "token": token,
            "notification": { "title": TITLE, "body": TEST_BODY },
            "data": { "type": "test", "route": super::TEST_ROUTE },
            "android": {
                "priority": "high",
                "collapse_key": "test",
                "notification": { "tag": "test", "channel_id": "admin_messages" },
            },
        }
    })
}

pub fn message(token: &str, kind: &Kind) -> Value {
    match kind {
        Kind::RegistrationPending { pending } => registration_message(token, *pending),
        Kind::AdminMessage { id, title, body } => admin_message(token, id, title, body),
        Kind::Test => test_message(token),
    }
}

fn unix_now() -> u64 {
    SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .map(|d| d.as_secs())
        .unwrap_or(0)
}

fn token_is_rejected(status: u16, body: &Value) -> bool {
    let error = &body["error"];
    let details = error["details"].as_array().cloned().unwrap_or_default();
    let code = |c: &str| details.iter().any(|d| d["errorCode"] == c);
    match status {
        404 => code("UNREGISTERED") || error["status"] == "NOT_FOUND",
        400 => {
            error["status"] == "INVALID_ARGUMENT"
                && details.iter().any(|d| {
                    d["fieldViolations"]
                        .as_array()
                        .is_some_and(|v| v.iter().any(|f| f["field"] == "message.token"))
                })
        }
        _ => false,
    }
}

fn error_reason(body: &Value) -> Option<String> {
    let error = &body["error"];
    error["details"]
        .as_array()
        .into_iter()
        .flatten()
        .find_map(|d| d["errorCode"].as_str())
        .or_else(|| error["status"].as_str())
        .map(str::to_string)
}

impl Fcm {
    pub fn from_config(config: &Config) -> Result<Fcm, String> {
        let raw = config
            .fcm_service_account_json
            .as_deref()
            .filter(|s| !s.trim().is_empty())
            .ok_or("FCM_SERVICE_ACCOUNT_JSON is not set")?;
        let account = parse_service_account(raw)
            .ok_or("FCM_SERVICE_ACCOUNT_JSON is not a service account JSON nor base64 of one")?;
        let der = pem_der(&account.private_key)
            .and_then(|d| pkcs8_to_pkcs1(&d))
            .ok_or("FCM service account private_key is not a PKCS#8 RSA key")?;
        let key = EncodingKey::from_rsa_der(&der);
        let audience = account
            .token_uri
            .clone()
            .filter(|u| !u.is_empty())
            .unwrap_or_else(|| TOKEN_URI.to_string());
        sign_assertion(
            &key,
            account.private_key_id.as_deref(),
            &account.client_email,
            &audience,
            unix_now(),
        )
        .map_err(|_| "FCM service account private_key cannot sign RS256".to_string())?;
        let override_url = |v: &Option<String>| v.clone().filter(|u| !u.trim().is_empty());
        let token_url = override_url(&config.fcm_token_url).unwrap_or_else(|| audience.clone());
        let base = override_url(&config.fcm_base_url).unwrap_or_else(|| FCM_BASE.to_string());
        let http = reqwest::Client::builder()
            .redirect(reqwest::redirect::Policy::none())
            .timeout(Duration::from_secs(10))
            .build()
            .map_err(|e| e.to_string())?;
        Ok(Fcm {
            key,
            key_id: account.private_key_id,
            client_email: account.client_email,
            audience,
            token_url,
            send_url: format!(
                "{}/v1/projects/{}/messages:send",
                base.trim_end_matches('/'),
                account.project_id
            ),
            http,
            cached: Mutex::new(None),
        })
    }

    async fn access_token(&self) -> Option<String> {
        let mut cached = self.cached.lock().await;
        if let Some((token, until)) = cached.as_ref()
            && Instant::now() < *until
        {
            return Some(token.clone());
        }
        let assertion = sign_assertion(
            &self.key,
            self.key_id.as_deref(),
            &self.client_email,
            &self.audience,
            unix_now(),
        )
        .ok()?;
        let res = self
            .http
            .post(&self.token_url)
            .header(
                reqwest::header::CONTENT_TYPE,
                "application/x-www-form-urlencoded",
            )
            .body(format!("grant_type={GRANT}&assertion={assertion}"))
            .send()
            .await;
        let res = match res {
            Ok(r) if r.status().is_success() => r,
            Ok(r) => {
                tracing::warn!(status = r.status().as_u16(), "FCM access token refused");
                return None;
            }
            Err(e) => {
                tracing::warn!(error = %e.without_url(), "FCM token endpoint unreachable");
                return None;
            }
        };
        let body: Value = serde_json::from_slice(&res.bytes().await.ok()?).ok()?;
        let token = body["access_token"].as_str()?.to_string();
        let lifetime = Duration::from_secs(body["expires_in"].as_u64().unwrap_or(3600));
        *cached = Some((
            token.clone(),
            Instant::now() + lifetime.saturating_sub(REFRESH_MARGIN),
        ));
        Some(token)
    }

    async fn forget_access_token(&self) {
        *self.cached.lock().await = None;
    }

    pub async fn send(&self, message: &Value) -> Sent {
        let Some(access) = self.access_token().await else {
            return Sent::failed(None, "token_refused");
        };
        let res = self
            .http
            .post(&self.send_url)
            .bearer_auth(access)
            .header(reqwest::header::CONTENT_TYPE, "application/json")
            .body(message.to_string())
            .send()
            .await;
        let res = match res {
            Ok(r) => r,
            Err(e) => {
                tracing::warn!(error = %e.without_url(), "FCM unreachable");
                return Sent::failed(None, "unreachable");
            }
        };
        let status = res.status().as_u16();
        if status == 200 {
            return Sent::delivered(status);
        }
        let body: Value =
            serde_json::from_slice(&res.bytes().await.unwrap_or_default()).unwrap_or(Value::Null);
        let reason = error_reason(&body);
        if token_is_rejected(status, &body) {
            return Sent::gone(status, reason);
        }
        if status == 401 {
            self.forget_access_token().await;
        }
        tracing::warn!(
            status,
            reason = %reason.as_deref().unwrap_or(""),
            "FCM refused the notification"
        );
        Sent::refused(status, reason)
    }
}
