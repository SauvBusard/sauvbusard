use super::Sent;
use crate::config::{ApnsEnv, Config};
use base64::Engine;
use base64::engine::general_purpose::STANDARD;
use jsonwebtoken::{Algorithm, EncodingKey, Header};
use serde::Serialize;
use serde_json::Value;
use std::sync::Mutex;
use std::time::{Duration, Instant, SystemTime, UNIX_EPOCH};

const PRODUCTION: &str = "https://api.push.apple.com";
const SANDBOX: &str = "https://api.sandbox.push.apple.com";
const TOKEN_TTL: Duration = Duration::from_secs(50 * 60);

pub struct Apns {
    key: EncodingKey,
    key_id: String,
    team_id: String,
    topic: String,
    base_url: String,
    http: reqwest::Client,
    cached: Mutex<Option<(String, Instant)>>,
}

#[derive(Serialize)]
struct Claims<'a> {
    iss: &'a str,
    iat: u64,
}

pub fn parse_p8(raw: &str) -> Option<Vec<u8>> {
    let raw = raw.trim().replace("\\n", "\n");
    let pem = if raw.contains("-----BEGIN") {
        raw
    } else {
        let decoded = STANDARD
            .decode(raw.split_whitespace().collect::<String>())
            .ok()?;
        String::from_utf8(decoded).ok()?
    };
    pem_der(&pem)
}

pub fn pem_der(pem: &str) -> Option<Vec<u8>> {
    let body: String = pem
        .replace("\\n", "\n")
        .lines()
        .map(str::trim)
        .filter(|l| !l.is_empty() && !l.starts_with("-----"))
        .collect();
    STANDARD.decode(body).ok().filter(|der| !der.is_empty())
}

pub fn sign_provider_token(
    key: &EncodingKey,
    key_id: &str,
    team_id: &str,
    iat: u64,
) -> Result<String, jsonwebtoken::errors::Error> {
    let mut header = Header::new(Algorithm::ES256);
    header.typ = None;
    header.kid = Some(key_id.to_string());
    jsonwebtoken::encode(&header, &Claims { iss: team_id, iat }, key)
}

fn unix_now() -> u64 {
    SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .map(|d| d.as_secs())
        .unwrap_or(0)
}

impl Apns {
    pub fn from_config(config: &Config) -> Result<Apns, String> {
        let present = |v: &Option<String>| v.as_deref().is_some_and(|s| !s.trim().is_empty());
        if !present(&config.apns_key_p8)
            || !present(&config.apns_key_id)
            || !present(&config.apns_team_id)
        {
            return Err("APNS_KEY_P8, APNS_KEY_ID and APNS_TEAM_ID are not all set".into());
        }
        let der = parse_p8(config.apns_key_p8.as_deref().unwrap_or_default())
            .ok_or("APNS_KEY_P8 is not a PEM key nor base64 of one")?;
        let key = EncodingKey::from_ec_der(&der);
        let key_id = config
            .apns_key_id
            .clone()
            .unwrap_or_default()
            .trim()
            .to_string();
        let team_id = config
            .apns_team_id
            .clone()
            .unwrap_or_default()
            .trim()
            .to_string();
        sign_provider_token(&key, &key_id, &team_id, unix_now())
            .map_err(|_| "APNS_KEY_P8 is not a P-256 private key in PKCS#8 form".to_string())?;
        let base_url = config
            .apns_base_url
            .clone()
            .filter(|u| !u.trim().is_empty())
            .unwrap_or_else(|| {
                match config.apns_env {
                    ApnsEnv::Production => PRODUCTION,
                    ApnsEnv::Sandbox => SANDBOX,
                }
                .to_string()
            });
        let http = reqwest::Client::builder()
            .http2_prior_knowledge()
            .redirect(reqwest::redirect::Policy::none())
            .timeout(Duration::from_secs(10))
            .build()
            .map_err(|e| e.to_string())?;
        Ok(Apns {
            key,
            key_id,
            team_id,
            topic: config.apns_topic.clone(),
            base_url: base_url.trim_end_matches('/').to_string(),
            http,
            cached: Mutex::new(None),
        })
    }

    fn provider_token(&self) -> Option<String> {
        let mut cached = self.cached.lock().unwrap_or_else(|e| e.into_inner());
        if let Some((token, at)) = cached.as_ref()
            && at.elapsed() < TOKEN_TTL
        {
            return Some(token.clone());
        }
        let token = sign_provider_token(&self.key, &self.key_id, &self.team_id, unix_now()).ok()?;
        *cached = Some((token.clone(), Instant::now()));
        Some(token)
    }

    fn forget_provider_token(&self) {
        *self.cached.lock().unwrap_or_else(|e| e.into_inner()) = None;
    }

    pub async fn send(&self, device_token: &str, payload: &Value, collapse_id: &str) -> Sent {
        let Some(jwt) = self.provider_token() else {
            return Sent::failed(None, "token_refused");
        };
        let res = self
            .http
            .post(format!("{}/3/device/{device_token}", self.base_url))
            .header("authorization", format!("bearer {jwt}"))
            .header("apns-topic", &self.topic)
            .header("apns-push-type", "alert")
            .header("apns-priority", "10")
            .header("apns-collapse-id", collapse_id)
            .header(reqwest::header::CONTENT_TYPE, "application/json")
            .body(payload.to_string())
            .send()
            .await;
        let res = match res {
            Ok(r) => r,
            Err(e) => {
                tracing::warn!(error = %e.without_url(), "APNs unreachable");
                return Sent::failed(None, "unreachable");
            }
        };
        let status = res.status().as_u16();
        if status == 200 {
            return Sent::delivered(status);
        }
        let reason = reason(res).await;
        let kept = (!reason.is_empty()).then(|| reason.clone());
        match (status, reason.as_str()) {
            (410, _) | (400, "BadDeviceToken" | "DeviceTokenNotForTopic") => {
                Sent::gone(status, kept)
            }
            (403, "ExpiredProviderToken" | "InvalidProviderToken") => {
                self.forget_provider_token();
                tracing::warn!(reason = %reason, "APNs refused the provider token");
                Sent::refused(status, kept)
            }
            _ => {
                tracing::warn!(status, reason = %reason, "APNs refused the notification");
                Sent::refused(status, kept)
            }
        }
    }
}

async fn reason(res: reqwest::Response) -> String {
    let body = res.bytes().await.unwrap_or_default();
    serde_json::from_slice::<Value>(&body)
        .ok()
        .and_then(|v| v.get("reason")?.as_str().map(str::to_string))
        .unwrap_or_default()
}
