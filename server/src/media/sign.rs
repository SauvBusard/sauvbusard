use crate::clock::Clock;
use crate::domain::time;
use base64::Engine;
use base64::engine::general_purpose::URL_SAFE_NO_PAD;
use hkdf::Hkdf;
use hmac::{Hmac, KeyInit, Mac};
use sha2::Sha256;
use std::sync::Arc;

const INFO: &[u8] = b"sauvbusard/media-url/v1";

pub struct UrlSigner {
    key: [u8; 32],
    ttl_s: u64,
    clock: Arc<Clock>,
}

pub struct Signed {
    pub path: String,
    pub expires_at: String,
}

impl UrlSigner {
    pub fn new(secret: &[u8], ttl_s: u64, clock: Arc<Clock>) -> Self {
        let mut key = [0u8; 32];
        Hkdf::<Sha256>::new(None, secret)
            .expand(INFO, &mut key)
            .expect("32 bytes is a valid HKDF output length");
        Self { key, ttl_s, clock }
    }

    fn mac(&self, id: &str, user: &str, exp: i64) -> Hmac<Sha256> {
        let mut mac = Hmac::<Sha256>::new_from_slice(&self.key).expect("any key length");
        mac.update(format!("video:{id}:{user}:{exp}").as_bytes());
        mac
    }

    pub fn sign(&self, id: &str, user: &str) -> Signed {
        let expires = self.clock.now() + chrono::Duration::seconds(self.ttl_s as i64);
        let exp = expires.timestamp();
        let sig = URL_SAFE_NO_PAD.encode(self.mac(id, user, exp).finalize().into_bytes());
        Signed {
            path: format!("/api/v1/videos/{id}/content?exp={exp}&u={user}&sig={sig}"),
            expires_at: time::fmt(expires),
        }
    }

    pub fn verify(&self, id: &str, user: &str, exp: i64, sig: &str) -> bool {
        if exp <= self.clock.now().timestamp() {
            return false;
        }
        let Ok(raw) = URL_SAFE_NO_PAD.decode(sig) else {
            return false;
        };
        self.mac(id, user, exp).verify_slice(&raw).is_ok()
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn known_answer_signature() {
        let signer = UrlSigner::new(b"known-answer-secret", 60, Arc::new(Clock::default()));
        let sig =
            URL_SAFE_NO_PAD.encode(signer.mac("v1", "u1", 4102444800).finalize().into_bytes());
        assert_eq!(sig, "GcxAq0O5EQmYqUrUaRrUEqnGUK3v6gH-vEY2qDSPsIk");
        assert!(signer.verify(
            "v1",
            "u1",
            4102444800,
            "GcxAq0O5EQmYqUrUaRrUEqnGUK3v6gH-vEY2qDSPsIk"
        ));
    }
}
