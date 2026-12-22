use argon2::password_hash::phc::PasswordHash;
use argon2::password_hash::{PasswordHasher, PasswordVerifier};
use argon2::{Algorithm, Argon2, Params, Version};

fn argon() -> Argon2<'static> {
    let params = Params::new(19 * 1024, 2, 1, None).expect("argon2 params");
    Argon2::new(Algorithm::Argon2id, Version::V0x13, params)
}

pub async fn hash(password: String) -> Result<String, String> {
    tokio::task::spawn_blocking(move || {
        argon()
            .hash_password(password.as_bytes())
            .map(|h| h.to_string())
            .map_err(|e| e.to_string())
    })
    .await
    .map_err(|e| e.to_string())?
}

pub async fn verify(password: String, hash: String) -> bool {
    tokio::task::spawn_blocking(move || match PasswordHash::new(&hash) {
        Ok(parsed) => argon()
            .verify_password(password.as_bytes(), &parsed)
            .is_ok(),
        Err(_) => false,
    })
    .await
    .unwrap_or(false)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn known_answer_argon2id_hash() {
        let hash = argon()
            .hash_password_with_salt(b"known answer password", b"somesaltsomesalt")
            .unwrap()
            .to_string();
        assert_eq!(
            hash,
            "$argon2id$v=19$m=19456,t=2,p=1$c29tZXNhbHRzb21lc2FsdA$antsibcIz3Twyh1huTj7//GvXZQOXRWBXdtq8kbADVQ"
        );
        assert!(
            argon()
                .verify_password(b"known answer password", &PasswordHash::new(&hash).unwrap())
                .is_ok()
        );
    }

    #[tokio::test]
    async fn hashes_use_a_fresh_salt_and_verify() {
        let a = hash("pw".into()).await.unwrap();
        let b = hash("pw".into()).await.unwrap();
        assert_ne!(a, b);
        assert!(verify("pw".into(), a).await);
        assert!(!verify("other".into(), b).await);
    }
}
