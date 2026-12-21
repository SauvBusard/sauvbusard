mod common;

use axum::http::{Method, StatusCode, header};
use common::*;
use image::codecs::jpeg::JpegEncoder;
use image::{ImageBuffer, Rgb};
use serde_json::{Value, json};

fn jpeg_with_exif(width: u32, height: u32) -> Vec<u8> {
    let img: ImageBuffer<Rgb<u8>, Vec<u8>> = ImageBuffer::from_fn(width, height, |x, y| {
        Rgb([(x % 256) as u8, (y % 256) as u8, 128])
    });
    let mut plain = Vec::new();
    JpegEncoder::new_with_quality(&mut plain, 90)
        .encode_image(&img)
        .unwrap();
    let mut exif = b"Exif\0\0".to_vec();
    exif.extend_from_slice(b"GPSLatitude=48.69012;GPSLongitude=6.18234;SECRET-MARKER");
    let len = (exif.len() + 2) as u16;
    let mut out = vec![0xFF, 0xD8, 0xFF, 0xE1];
    out.extend_from_slice(&len.to_be_bytes());
    out.extend_from_slice(&exif);
    out.extend_from_slice(&plain[2..]);
    out
}

fn multipart(fields: &[(&str, &str)], file: &[u8]) -> (String, Vec<u8>) {
    let boundary = "----sauvbusard-test-boundary";
    let mut body = Vec::new();
    for (k, v) in fields {
        body.extend_from_slice(
            format!("--{boundary}\r\nContent-Disposition: form-data; name=\"{k}\"\r\n\r\n{v}\r\n")
                .as_bytes(),
        );
    }
    body.extend_from_slice(
        format!("--{boundary}\r\nContent-Disposition: form-data; name=\"file\"; filename=\"p.jpg\"\r\nContent-Type: image/jpeg\r\n\r\n").as_bytes(),
    );
    body.extend_from_slice(file);
    body.extend_from_slice(format!("\r\n--{boundary}--\r\n").as_bytes());
    (format!("multipart/form-data; boundary={boundary}"), body)
}

fn contains(haystack: &[u8], needle: &[u8]) -> bool {
    haystack.windows(needle.len()).any(|w| w == needle)
}

#[tokio::test]
async fn photo_upload_strips_exif_and_is_idempotent() {
    let app = TestApp::seeded().await;
    let t = app.token(ALICE);
    let raw = jpeg_with_exif(3000, 1500);
    assert!(contains(&raw, b"SECRET-MARKER"));
    let pid = uid(7001);
    let (ct, body) = multipart(&[("id", &pid), ("observation_id", OBS_PLAIN)], &raw);
    let (s, _, bytes) = app
        .send_raw(
            Method::POST,
            "/api/v1/photos",
            Some(&t),
            Some((ct.clone(), body.clone())),
        )
        .await;
    assert_eq!(s, StatusCode::CREATED);
    let photo: Value = serde_json::from_slice(&bytes).unwrap();
    assert_eq!(photo["width"], 2048);
    assert_eq!(photo["height"], 1024);
    assert_eq!(
        photo["url_thumb"],
        format!("/api/v1/photos/{pid}?size=thumb")
    );

    let (s, _, _) = app
        .send_raw(Method::POST, "/api/v1/photos", Some(&t), Some((ct, body)))
        .await;
    assert_eq!(s, StatusCode::OK);

    let (s, h, full) = app
        .send_raw(
            Method::GET,
            &format!("/api/v1/photos/{pid}"),
            Some(&t),
            None,
        )
        .await;
    assert_eq!(s, StatusCode::OK);
    assert_eq!(h[header::CONTENT_TYPE], "image/jpeg");
    assert_eq!(
        h[header::CACHE_CONTROL],
        "private, max-age=31536000, immutable"
    );
    assert!(full.starts_with(&[0xFF, 0xD8]));
    assert!(
        !contains(&full, b"SECRET-MARKER")
            && !contains(&full, b"Exif")
            && !contains(&full, b"GPSLatitude")
    );
    let decoded = image::load_from_memory(&full).unwrap();
    assert_eq!(decoded.width(), 2048);

    let (s, _, thumb) = app
        .send_raw(
            Method::GET,
            &format!("/api/v1/photos/{pid}?size=thumb"),
            Some(&t),
            None,
        )
        .await;
    assert_eq!(s, StatusCode::OK);
    let decoded = image::load_from_memory(&thumb).unwrap();
    assert_eq!((decoded.width(), decoded.height()), (400, 200));
    assert!(!contains(&thumb, b"SECRET-MARKER"));

    let (_, o) = app.get(&format!("/observations/{OBS_PLAIN}"), BOB).await;
    assert_eq!(o["photos"].as_array().unwrap().len(), 1);
    let (_, pull) = app.get("/sync/pull", ALICE).await;
    let item = pull["observations"]
        .as_array()
        .unwrap()
        .iter()
        .find(|o| o["id"] == OBS_PLAIN)
        .unwrap();
    assert_eq!(item["photos"][0]["id"], pid);

    let (s, _, _) = app
        .send_raw(Method::GET, &format!("/api/v1/photos/{pid}"), None, None)
        .await;
    assert_eq!(s, StatusCode::UNAUTHORIZED);
    assert_eq!(
        app.delete(&format!("/photos/{pid}"), BOB).await,
        StatusCode::FORBIDDEN
    );
    assert_eq!(
        app.delete(&format!("/photos/{pid}"), ALICE).await,
        StatusCode::NO_CONTENT
    );
    let bob = app.token(BOB);
    for (token, expected) in [(&bob, StatusCode::NOT_FOUND), (&t, StatusCode::OK)] {
        let (s, _, _) = app
            .send_raw(
                Method::GET,
                &format!("/api/v1/photos/{pid}"),
                Some(token),
                None,
            )
            .await;
        assert_eq!(s, expected);
    }
}

#[tokio::test]
async fn photo_upload_validates_input_and_permissions() {
    let app = TestApp::seeded().await;
    let raw = jpeg_with_exif(64, 64);
    let upload = |user: &str, fields: Vec<(&str, String)>, file: Vec<u8>| {
        let t = app.token(user);
        let fields: Vec<(String, String)> = fields
            .into_iter()
            .map(|(k, v)| (k.to_string(), v))
            .collect();
        let app = &app;
        async move {
            let refs: Vec<(&str, &str)> = fields
                .iter()
                .map(|(k, v)| (k.as_str(), v.as_str()))
                .collect();
            let (ct, body) = multipart(&refs, &file);
            let (s, _, bytes) = app
                .send_raw(Method::POST, "/api/v1/photos", Some(&t), Some((ct, body)))
                .await;
            (
                s,
                serde_json::from_slice::<Value>(&bytes).unwrap_or(Value::Null),
            )
        }
    };
    let (s, _) = upload(
        BOB,
        vec![("id", uid(7101)), ("observation_id", OBS_PLAIN.into())],
        raw.clone(),
    )
    .await;
    assert_eq!(s, StatusCode::FORBIDDEN);
    let (s, _) = upload(
        ALICE,
        vec![("id", uid(7102)), ("observation_id", uid(1))],
        raw.clone(),
    )
    .await;
    assert_eq!(s, StatusCode::NOT_FOUND);
    let (s, v) = upload(ALICE, vec![("id", uid(7103))], raw.clone()).await;
    assert_eq!(
        (s, v["code"].as_str()),
        (StatusCode::UNPROCESSABLE_ENTITY, Some("validation"))
    );
    let (s, v) = upload(
        ALICE,
        vec![("id", uid(7104)), ("observation_id", OBS_PLAIN.into())],
        b"GIF89a-not-an-accepted-image".to_vec(),
    )
    .await;
    assert_eq!(
        (s, v["errors"][0]["field"].as_str()),
        (StatusCode::UNPROCESSABLE_ENTITY, Some("file"))
    );
    let (s, _) = upload(
        COORD,
        vec![("id", uid(7105)), ("nest_id", NEST.into())],
        raw.clone(),
    )
    .await;
    assert_eq!(s, StatusCode::CREATED);
    let (s, _) = upload(BOB, vec![("id", uid(7106)), ("nest_id", NEST.into())], raw).await;
    assert_eq!(s, StatusCode::FORBIDDEN);
    let (_, detail) = app.get(&format!("/nests/{NEST}"), BOB).await;
    assert_eq!(detail["photos"].as_array().unwrap().len(), 1);
}

#[tokio::test]
async fn delete_account_anonymises_data() {
    let app = TestApp::seeded().await;
    sqlx::query(
        "INSERT OR REPLACE INTO nest_farmer_contacts (nest_id, contact, updated_at) VALUES (?, 'Ferme fictive, 00 00 00 00 00', '2026-01-01T00:00:00Z')",
    )
    .bind(NEST)
    .execute(&app.state.pool)
    .await
    .unwrap();
    let (s, _, v) = app
        .send(
            Method::DELETE,
            "/api/v1/me",
            Some(&app.token(ALICE)),
            Some(json!({"password": "wrong-password-1", "observations": "anonymise", "immediate": true})),
        )
        .await;
    assert_eq!(
        (s, v["code"].as_str()),
        (StatusCode::UNAUTHORIZED, Some("invalid_credentials"))
    );

    let (s, _, _) = app
        .send(
            Method::DELETE,
            "/api/v1/me",
            Some(&app.token(ALICE)),
            Some(json!({"password": PASSWORD, "observations": "anonymise", "immediate": true})),
        )
        .await;
    assert_eq!(s, StatusCode::NO_CONTENT);

    let (s, _) = app.get("/me", ALICE).await;
    assert_eq!(s, StatusCode::UNAUTHORIZED);
    let (s, o) = app.get(&format!("/observations/{OBS_PLAIN}"), BOB).await;
    assert_eq!(s, StatusCode::OK);
    assert_eq!(o["author_id"], Value::Null);
    assert_eq!(o["author_pseudonym"], Value::Null);
    let (_, n) = app.get(&format!("/nests/{NEST}"), COORD).await;
    assert_eq!(n["author_id"], Value::Null);
    assert_eq!(n["chicks"].as_array().unwrap().len(), 1);
    let (_, sens) = app
        .get(&format!("/observations/{OBS_SENSITIVE}"), BOB)
        .await;
    assert_eq!(sens["location_precision"], "blurred");
    let (login, _, _) = app
        .anon(
            Method::POST,
            "/auth/login",
            Some(json!({"login": "alice_test", "password": PASSWORD})),
        )
        .await;
    assert_eq!(login, StatusCode::UNAUTHORIZED);
    let received: i64 = sqlx::query_scalar("SELECT COUNT(*) FROM endorsements WHERE user_id = ?")
        .bind(ALICE)
        .fetch_one(&app.state.pool)
        .await
        .unwrap();
    assert_eq!(received, 0);
    let consents: i64 = sqlx::query_scalar("SELECT COUNT(*) FROM consents WHERE user_id = ?")
        .bind(ALICE)
        .fetch_one(&app.state.pool)
        .await
        .unwrap();
    assert_eq!(consents, 0);
    let contacts: i64 =
        sqlx::query_scalar("SELECT COUNT(*) FROM nest_farmer_contacts WHERE nest_id = ?")
            .bind(NEST)
            .fetch_one(&app.state.pool)
            .await
            .unwrap();
    assert_eq!(contacts, 0);
}

#[tokio::test]
async fn delete_account_can_hard_delete_data_and_photos() {
    let app = TestApp::seeded().await;
    let t = app.token(ALICE);
    let pid = uid(7201);
    let (ct, body) = multipart(
        &[("id", &pid), ("observation_id", OBS_PLAIN)],
        &jpeg_with_exif(64, 64),
    );
    let (s, _, _) = app
        .send_raw(Method::POST, "/api/v1/photos", Some(&t), Some((ct, body)))
        .await;
    assert_eq!(s, StatusCode::CREATED);
    let file = app
        .dir
        .path()
        .join("photos/photos")
        .join(format!("{pid}.jpg"));
    assert!(file.exists());

    let (s, _, _) = app
        .send(
            Method::DELETE,
            "/api/v1/me",
            Some(&t),
            Some(json!({"password": PASSWORD, "observations": "delete", "immediate": true})),
        )
        .await;
    assert_eq!(s, StatusCode::NO_CONTENT);
    let (s, _) = app.get(&format!("/observations/{OBS_PLAIN}"), BOB).await;
    assert_eq!(s, StatusCode::NOT_FOUND);
    let (s, _) = app.get(&format!("/nests/{NEST}"), ADMIN).await;
    assert_eq!(s, StatusCode::NOT_FOUND);
    assert!(!file.exists());
    let leftovers: i64 = sqlx::query_scalar("SELECT (SELECT COUNT(*) FROM observations WHERE author_id IS NULL) + (SELECT COUNT(*) FROM nest_visits) + (SELECT COUNT(*) FROM nest_chicks) + (SELECT COUNT(*) FROM nest_farmer_contacts)")
        .fetch_one(&app.state.pool)
        .await
        .unwrap();
    assert_eq!(leftovers, 0);
    let (_, bob) = app.get("/observations?mine=true", BOB).await;
    assert_eq!(bob["items"].as_array().unwrap().len(), 3);
}

#[tokio::test]
async fn patch_me_and_pseudonym_uniqueness() {
    let app = TestApp::seeded().await;
    let t = app.token(ALICE);
    let (s, _, v) = app
        .send(
            Method::PATCH,
            "/api/v1/me",
            Some(&t),
            Some(json!({"pseudonym": "BOB_TEST"})),
        )
        .await;
    assert_eq!(
        (s, v["code"].as_str()),
        (StatusCode::CONFLICT, Some("pseudonym_taken"))
    );
    let (s, _, v) = app
        .send(
            Method::PATCH,
            "/api/v1/me",
            Some(&t),
            Some(json!({"pseudonym": "alice_new", "display_name": null, "locale": "en"})),
        )
        .await;
    assert_eq!(s, StatusCode::OK);
    assert_eq!(
        (
            v["pseudonym"].as_str(),
            v["display_name"].is_null(),
            v["locale"].as_str()
        ),
        (Some("alice_new"), true, Some("en"))
    );
    let (s, _, _) = app
        .send(
            Method::PATCH,
            "/api/v1/me",
            Some(&t),
            Some(json!({"locale": "de"})),
        )
        .await;
    assert_eq!(s, StatusCode::UNPROCESSABLE_ENTITY);
}

#[tokio::test]
async fn cli_seed_is_idempotent() {
    let app = TestApp::seeded().await;
    app.seed().await;
    let n: i64 = sqlx::query_scalar("SELECT COUNT(*) FROM observations")
        .fetch_one(&app.state.pool)
        .await
        .unwrap();
    assert_eq!(n, 6);
}
