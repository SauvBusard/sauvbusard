use base64::Engine;
use base64::engine::general_purpose::URL_SAFE_NO_PAD;
use jsonwebtoken::{Algorithm, DecodingKey, EncodingKey, Header, Validation, decode, encode};
use rand::RngCore;
use serde::{Deserialize, Serialize};
use sha2::{Digest, Sha256};

#[derive(Serialize, Deserialize)]
pub struct Claims {
    pub sub: String,
    pub role: String,
    #[serde(default)]
    pub mfa: bool,
    #[serde(default)]
    pub sid: String,
    pub iat: u64,
    pub exp: u64,
}

pub enum TokenError {
    Expired,
    Invalid,
}

pub fn issue_access(
    secret: &[u8],
    user_id: &str,
    role: &str,
    mfa: bool,
    sid: &str,
    ttl_s: u64,
) -> Result<String, String> {
    let iat = chrono::Utc::now().timestamp() as u64;
    let claims = Claims {
        sub: user_id.into(),
        role: role.into(),
        mfa,
        sid: sid.into(),
        iat,
        exp: iat + ttl_s,
    };
    let key = EncodingKey::from_secret(secret).map_err(|e| e.to_string())?;
    encode(&Header::new(Algorithm::HS256), &claims, &key).map_err(|e| e.to_string())
}

pub fn verify_access(secret: &[u8], token: &str) -> Result<Claims, TokenError> {
    let mut v = Validation::new(Algorithm::HS256);
    v.leeway = 0;
    v.set_required_spec_claims(&["exp", "sub"]);
    let key = DecodingKey::from_secret(secret).map_err(|_| TokenError::Invalid)?;
    match decode::<Claims>(token, &key, &v) {
        Ok(d) => Ok(d.claims),
        Err(e) if matches!(e.kind(), jsonwebtoken::errors::ErrorKind::ExpiredSignature) => {
            Err(TokenError::Expired)
        }
        Err(_) => Err(TokenError::Invalid),
    }
}

pub fn new_refresh_token() -> String {
    let mut b = [0u8; 32];
    rand::thread_rng().fill_bytes(&mut b);
    URL_SAFE_NO_PAD.encode(b)
}

pub fn hash_refresh(token: &str) -> String {
    let d = Sha256::digest(token.as_bytes());
    d.iter().map(|b| format!("{b:02x}")).collect()
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn known_answer_refresh_hash() {
        assert_eq!(
            hash_refresh("abc"),
            "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad"
        );
    }
}
