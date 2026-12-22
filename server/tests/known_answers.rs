use base64::Engine;
use base64::engine::general_purpose::URL_SAFE_NO_PAD;
use sauvbusard_server::auth::crypto::{AccountKeys, hotp, totp_code};
use sauvbusard_server::auth::password;
use sauvbusard_server::clock::Clock;
use sauvbusard_server::exports::public::pid;
use sauvbusard_server::media::sign::UrlSigner;
use serde_json::Value;
use std::sync::Arc;

const KEY: &str = "AAECAwQFBgcICQoLDA0ODxAREhMUFRYXGBkaGxwdHh8=";

#[test]
fn recovery_code_hash_is_stable() {
    let keys = AccountKeys::from_base64(KEY).unwrap();
    let expected = "b5a4c6d04dc25ee4c19c94bfa23a68bfca43ee79333f7247bbc9e7667cbfcf35";
    assert_eq!(keys.hash_code("recovery", "abcdefghijkl"), expected);
    assert!(keys.code_matches("recovery", "abcdefghijkl", expected));
    assert!(!keys.code_matches("reset", "abcdefghijkl", expected));
}

#[test]
fn stored_totp_ciphertext_still_decrypts() {
    let keys = AccountKeys::from_base64(KEY).unwrap();
    let stored = "v1:AAECAwQFBgcICQoLA2YPbhZKiJ/gafEGFONlXgxnTlxJ4h6bcU0wkynAltYIN48=";
    assert_eq!(
        keys.decrypt("user-1", stored).unwrap(),
        b"known answer secret"
    );
    assert!(keys.decrypt("user-2", stored).is_none());
}

#[test]
fn hotp_matches_rfc_4226() {
    let secret = b"12345678901234567890";
    let expected = ["755224", "287082", "359152", "969429", "338314"];
    for (counter, code) in expected.iter().enumerate() {
        assert_eq!(hotp(secret, counter as u64, 6), *code);
    }
    assert_eq!(totp_code(secret, 1), "287082");
}

#[test]
fn media_url_signature_is_stable() {
    let signer = UrlSigner::new(b"known-answer-secret", 60, Arc::new(Clock::default()));
    let sig = "GcxAq0O5EQmYqUrUaRrUEqnGUK3v6gH-vEY2qDSPsIk";
    assert!(URL_SAFE_NO_PAD.decode(sig).is_ok());
    assert!(signer.verify("v1", "u1", 4_102_444_800, sig));
    assert!(!signer.verify("v1", "u2", 4_102_444_800, sig));
}

#[test]
fn public_export_pseudonym_is_stable() {
    assert_eq!(
        pid("known-answer-salt", Some("user-1")),
        Value::String("f81cb4b1cf50".into())
    );
    assert_eq!(pid("known-answer-salt", None), Value::Null);
}

#[tokio::test]
async fn stored_argon2id_hash_still_verifies() {
    let stored = "$argon2id$v=19$m=19456,t=2,p=1$c29tZXNhbHRzb21lc2FsdA$antsibcIz3Twyh1huTj7//GvXZQOXRWBXdtq8kbADVQ";
    assert!(password::verify("known answer password".into(), stored.into()).await);
    assert!(!password::verify("another password".into(), stored.into()).await);
}

#[tokio::test]
async fn password_hashes_use_a_fresh_salt() {
    let a = password::hash("same input".into()).await.unwrap();
    let b = password::hash("same input".into()).await.unwrap();
    assert_ne!(a, b);
    assert!(password::verify("same input".into(), a).await);
}
