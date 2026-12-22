use aes_gcm::aead::{Aead, KeyInit, Payload};
use aes_gcm::{Aes256Gcm, Nonce};
use base64::Engine;
use base64::engine::general_purpose::STANDARD;
use hkdf::Hkdf;
use hmac::{Hmac, Mac};
use rand::RngExt;
use sha1::Sha1;
use sha2::Sha256;
use subtle::ConstantTimeEq;

const ENC_INFO: &[u8] = b"sauvbusard/totp-encryption/v1";
const PEPPER_INFO: &[u8] = b"sauvbusard/code-pepper/v1";
const ENC_PREFIX: &str = "v1:";
const B32: &[u8; 32] = b"abcdefghijklmnopqrstuvwxyz234567";

pub const TOTP_PERIOD_S: i64 = 30;
pub const TOTP_DIGITS: u32 = 6;

#[derive(Clone)]
pub struct AccountKeys {
    enc: [u8; 32],
    pepper: [u8; 32],
}

impl AccountKeys {
    pub fn from_base64(value: &str) -> Result<Self, String> {
        let raw = STANDARD
            .decode(value.trim())
            .map_err(|_| "ACCOUNT_SECRETS_KEY must be base64".to_string())?;
        if raw.len() != 32 {
            return Err("ACCOUNT_SECRETS_KEY must decode to exactly 32 bytes".into());
        }
        let hk = Hkdf::<Sha256>::new(None, &raw);
        let mut enc = [0u8; 32];
        let mut pepper = [0u8; 32];
        hk.expand(ENC_INFO, &mut enc).map_err(|e| e.to_string())?;
        hk.expand(PEPPER_INFO, &mut pepper)
            .map_err(|e| e.to_string())?;
        Ok(Self { enc, pepper })
    }

    pub fn encrypt(&self, user_id: &str, plaintext: &[u8]) -> Result<String, String> {
        let cipher = Aes256Gcm::new_from_slice(&self.enc).map_err(|e| e.to_string())?;
        let nonce: [u8; 12] = rand::random();
        let ct = cipher
            .encrypt(
                &Nonce::from(nonce),
                Payload {
                    msg: plaintext,
                    aad: user_id.as_bytes(),
                },
            )
            .map_err(|_| "encryption failed".to_string())?;
        let mut blob = nonce.to_vec();
        blob.extend_from_slice(&ct);
        Ok(format!("{ENC_PREFIX}{}", STANDARD.encode(blob)))
    }

    pub fn decrypt(&self, user_id: &str, stored: &str) -> Option<Vec<u8>> {
        let blob = STANDARD.decode(stored.strip_prefix(ENC_PREFIX)?).ok()?;
        if blob.len() < 13 {
            return None;
        }
        let (nonce, ct) = blob.split_at(12);
        Aes256Gcm::new_from_slice(&self.enc)
            .ok()?
            .decrypt(
                &Nonce::try_from(nonce).ok()?,
                Payload {
                    msg: ct,
                    aad: user_id.as_bytes(),
                },
            )
            .ok()
    }

    fn mac(&self, kind: &str, normalized: &str) -> Hmac<Sha256> {
        let mut mac = <Hmac<Sha256> as KeyInit>::new_from_slice(&self.pepper).expect("hmac key");
        mac.update(kind.as_bytes());
        mac.update(&[0]);
        mac.update(normalized.as_bytes());
        mac
    }

    pub fn hash_code(&self, kind: &str, normalized: &str) -> String {
        hex(&self.mac(kind, normalized).finalize().into_bytes())
    }

    pub fn code_matches(&self, kind: &str, normalized: &str, stored_hex: &str) -> bool {
        match unhex(stored_hex) {
            Some(bytes) => self.mac(kind, normalized).verify_slice(&bytes).is_ok(),
            None => false,
        }
    }
}

pub fn hex(bytes: &[u8]) -> String {
    bytes.iter().map(|b| format!("{b:02x}")).collect()
}

fn unhex(s: &str) -> Option<Vec<u8>> {
    if !s.len().is_multiple_of(2) || !s.is_ascii() {
        return None;
    }
    (0..s.len())
        .step_by(2)
        .map(|i| u8::from_str_radix(&s[i..i + 2], 16).ok())
        .collect()
}

pub fn ct_eq(a: &str, b: &str) -> bool {
    a.as_bytes().ct_eq(b.as_bytes()).into()
}

pub fn base32_encode(bytes: &[u8]) -> String {
    let mut out = String::new();
    let mut buffer = 0u32;
    let mut bits = 0;
    for &b in bytes {
        buffer = (buffer << 8) | u32::from(b);
        bits += 8;
        while bits >= 5 {
            bits -= 5;
            out.push(char::from(B32[((buffer >> bits) & 31) as usize]));
        }
    }
    if bits > 0 {
        out.push(char::from(B32[((buffer << (5 - bits)) & 31) as usize]));
    }
    out
}

pub fn base32_decode(s: &str) -> Option<Vec<u8>> {
    let mut out = Vec::new();
    let mut buffer = 0u32;
    let mut bits = 0;
    for c in s.chars().filter(|c| *c != '=' && *c != ' ') {
        let v = B32
            .iter()
            .position(|b| char::from(*b) == c.to_ascii_lowercase())? as u32;
        buffer = (buffer << 5) | v;
        bits += 5;
        if bits >= 8 {
            bits -= 8;
            out.push(((buffer >> bits) & 0xff) as u8);
        }
    }
    Some(out)
}

pub fn new_totp_secret() -> [u8; 20] {
    rand::random()
}

fn random_base32(len: usize) -> String {
    let mut rng = rand::rng();
    (0..len)
        .map(|_| char::from(B32[rng.random_range(0..32)]))
        .collect()
}

pub fn new_recovery_code() -> String {
    let raw = random_base32(12);
    format!("{}-{}-{}", &raw[0..4], &raw[4..8], &raw[8..12])
}

pub fn new_reset_code() -> String {
    let raw = random_base32(10).to_ascii_uppercase();
    format!("{}-{}", &raw[0..5], &raw[5..10])
}

pub fn normalize_code(code: &str) -> String {
    code.chars()
        .filter(|c| !c.is_whitespace() && *c != '-')
        .collect::<String>()
        .to_ascii_lowercase()
}

pub fn hotp(secret: &[u8], counter: u64, digits: u32) -> String {
    let mut mac = <Hmac<Sha1> as KeyInit>::new_from_slice(secret).expect("hmac key");
    mac.update(&counter.to_be_bytes());
    let h = mac.finalize().into_bytes();
    let offset = (h[19] & 0x0f) as usize;
    let bin = (u32::from(h[offset] & 0x7f) << 24)
        | (u32::from(h[offset + 1]) << 16)
        | (u32::from(h[offset + 2]) << 8)
        | u32::from(h[offset + 3]);
    let code = bin % 10u32.pow(digits);
    format!("{code:0width$}", width = digits as usize)
}

pub fn totp_step(unix_s: i64) -> i64 {
    unix_s.div_euclid(TOTP_PERIOD_S)
}

pub fn totp_code(secret: &[u8], step: i64) -> String {
    hotp(secret, step.max(0) as u64, TOTP_DIGITS)
}

pub fn totp_match(
    secret: &[u8],
    input: &str,
    now_unix_s: i64,
    last_step: Option<i64>,
) -> Option<i64> {
    let current = totp_step(now_unix_s);
    let mut found = None;
    for step in [current - 1, current, current + 1] {
        let ok = ct_eq(&totp_code(secret, step), input);
        if ok && last_step.is_none_or(|l| step > l) {
            found = Some(step);
        }
    }
    found
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn encrypt_uses_a_fresh_nonce_each_time() {
        let keys = AccountKeys::from_base64(&STANDARD.encode(rand::random::<[u8; 32]>())).unwrap();
        let a = keys.encrypt("u1", b"secret").unwrap();
        let b = keys.encrypt("u1", b"secret").unwrap();
        assert_ne!(a, b);
        let nonce = |s: &str| STANDARD.decode(&s[ENC_PREFIX.len()..]).unwrap()[..12].to_vec();
        assert_ne!(nonce(&a), nonce(&b));
        assert_ne!(nonce(&a), vec![0u8; 12]);
        assert_eq!(keys.decrypt("u1", &a).unwrap(), b"secret");
        assert_eq!(keys.decrypt("u1", &b).unwrap(), b"secret");
        assert!(keys.decrypt("u2", &a).is_none());
    }

    #[test]
    fn totp_secrets_are_random() {
        assert_ne!(new_totp_secret(), new_totp_secret());
    }

    const KAT_KEY: &str = "AAECAwQFBgcICQoLDA0ODxAREhMUFRYXGBkaGxwdHh8=";

    #[test]
    fn known_answer_code_hashes_and_ciphertext() {
        let keys = AccountKeys::from_base64(KAT_KEY).unwrap();
        assert_eq!(
            keys.hash_code("recovery", "abcdefghijkl"),
            "b5a4c6d04dc25ee4c19c94bfa23a68bfca43ee79333f7247bbc9e7667cbfcf35"
        );
        assert!(keys.code_matches(
            "recovery",
            "abcdefghijkl",
            "b5a4c6d04dc25ee4c19c94bfa23a68bfca43ee79333f7247bbc9e7667cbfcf35"
        ));
        assert_eq!(
            keys.decrypt(
                "user-1",
                "v1:AAECAwQFBgcICQoLA2YPbhZKiJ/gafEGFONlXgxnTlxJ4h6bcU0wkynAltYIN48="
            )
            .unwrap(),
            b"known answer secret"
        );
    }

    #[test]
    fn known_answer_hotp_rfc4226() {
        let secret = b"12345678901234567890";
        let expected = ["755224", "287082", "359152", "969429", "338314"];
        for (counter, code) in expected.iter().enumerate() {
            assert_eq!(hotp(secret, counter as u64, 6), *code);
        }
        assert_eq!(totp_code(secret, 1), "287082");
    }
}
