use super::crypto;
use chrono::{DateTime, Duration, Utc};
use std::collections::HashMap;
use std::sync::Mutex;

pub const CHALLENGE_TTL_S: i64 = 300;
pub const CHALLENGE_ATTEMPTS: u8 = 5;

struct Challenge {
    user_id: String,
    web: bool,
    remember: bool,
    attempts: u8,
    expires: DateTime<Utc>,
}

#[derive(Default)]
pub struct Challenges {
    map: Mutex<HashMap<String, Challenge>>,
}

impl Challenges {
    pub fn create(&self, user_id: &str, web: bool, remember: bool, now: DateTime<Utc>) -> String {
        let token = crypto::hex(&rand_bytes());
        let mut map = self.map.lock().unwrap_or_else(|e| e.into_inner());
        if map.len() > 10_000 {
            map.retain(|_, c| c.expires > now);
        }
        map.insert(
            token.clone(),
            Challenge {
                user_id: user_id.to_string(),
                web,
                remember,
                attempts: 0,
                expires: now + Duration::seconds(CHALLENGE_TTL_S),
            },
        );
        token
    }

    pub fn peek(&self, token: &str, now: DateTime<Utc>) -> Option<(String, bool, bool)> {
        let mut map = self.map.lock().unwrap_or_else(|e| e.into_inner());
        match map.get(token) {
            Some(c) if c.expires > now => Some((c.user_id.clone(), c.web, c.remember)),
            Some(_) => {
                map.remove(token);
                None
            }
            None => None,
        }
    }

    pub fn fail(&self, token: &str) {
        let mut map = self.map.lock().unwrap_or_else(|e| e.into_inner());
        if let Some(c) = map.get_mut(token) {
            c.attempts += 1;
            if c.attempts >= CHALLENGE_ATTEMPTS {
                map.remove(token);
            }
        }
    }

    pub fn finish(&self, token: &str) {
        self.map
            .lock()
            .unwrap_or_else(|e| e.into_inner())
            .remove(token);
    }
}

fn rand_bytes() -> [u8; 32] {
    use rand::RngCore;
    let mut b = [0u8; 32];
    rand::thread_rng().fill_bytes(&mut b);
    b
}
