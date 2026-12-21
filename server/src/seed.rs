use crate::app::AppState;
use crate::auth::{accounts, crypto, password, valid_password, valid_pseudonym};
use crate::domain::actor::load_actor;
use crate::domain::nests::{self, Child};
use crate::domain::observations::{self, Outcome};
use crate::domain::time;
use crate::routes::admin::{insert_sector, parse_sector};
use serde_json::{Map, Value};

fn items<'a>(doc: &'a Value, key: &str) -> &'a [Value] {
    doc.get(key)
        .and_then(Value::as_array)
        .map_or(&[], Vec::as_slice)
}

fn str_of<'a>(v: &'a Value, key: &str) -> Result<&'a str, String> {
    v.get(key)
        .and_then(Value::as_str)
        .ok_or_else(|| format!("missing {key}"))
}

fn entity_body(item: &Value) -> Result<(String, Value), String> {
    let author = str_of(item, "author_id")?.to_string();
    let mut m: Map<String, Value> = item.as_object().cloned().ok_or("entry must be an object")?;
    m.remove("author_id");
    let now = time::now();
    if !m.contains_key("id") {
        m.insert("id".into(), Value::from(uuid::Uuid::now_v7().to_string()));
    }
    let updated = m
        .get("updated_at")
        .cloned()
        .or_else(|| m.get("created_at").cloned())
        .unwrap_or(Value::from(now));
    m.entry("updated_at").or_insert(updated.clone());
    m.entry("created_at").or_insert(updated);
    Ok((author, Value::Object(m)))
}

pub async fn run(state: &AppState, doc: &Value) -> Result<String, String> {
    let e = |ctx: &str, err: String| format!("{ctx}: {err}");
    let mut counts = [0usize; 8];
    for u in items(doc, "users") {
        let id = str_of(u, "id")?;
        let pseudonym = str_of(u, "pseudonym")?;
        let pwd = str_of(u, "password")?;
        let role = u.get("role").and_then(Value::as_str).unwrap_or("observer");
        let status = u.get("status").and_then(Value::as_str).unwrap_or("active");
        if !valid_pseudonym(pseudonym)
            || !valid_password(pwd)
            || !["observer", "coordinator", "admin"].contains(&role)
            || !["pending", "active", "rejected", "suspended"].contains(&status)
        {
            return Err(format!("invalid user {id}"));
        }
        let exists: i64 = sqlx::query_scalar("SELECT COUNT(*) FROM users WHERE id = ?")
            .bind(id)
            .fetch_one(&state.pool)
            .await
            .map_err(|x| x.to_string())?;
        if exists > 0 {
            continue;
        }
        let hash = password::hash(pwd.to_string()).await?;
        let created = u
            .get("created_at")
            .and_then(Value::as_str)
            .and_then(time::normalize)
            .unwrap_or_else(time::now);
        let totp = match u.get("totp_secret").and_then(Value::as_str) {
            Some(b32) => {
                let raw =
                    crypto::base32_decode(b32).ok_or(format!("invalid totp_secret for {id}"))?;
                let keys = state
                    .keys
                    .as_deref()
                    .ok_or("ACCOUNT_SECRETS_KEY is required to seed totp_secret")?;
                Some(keys.encrypt(id, &raw)?)
            }
            None => None,
        };
        let mut tx = state
            .pool
            .begin_with("BEGIN IMMEDIATE")
            .await
            .map_err(|x| x.to_string())?;
        accounts::insert_user(
            &mut tx,
            &accounts::NewUser {
                id,
                pseudonym,
                display_name: u.get("display_name").and_then(Value::as_str),
                password_hash: &hash,
                role,
                status,
                registration_note: u.get("registration_note").and_then(Value::as_str),
                created_at: &created,
            },
        )
        .await
        .map_err(|x| e(id, x.to_string()))?;
        if let Some(reason) = u.get("status_reason").and_then(Value::as_str) {
            sqlx::query("UPDATE users SET status_reason = ? WHERE id = ?")
                .bind(reason)
                .bind(id)
                .execute(&mut *tx)
                .await
                .map_err(|x| e(id, x.to_string()))?;
        }
        if let Some(enc) = totp {
            sqlx::query("UPDATE users SET totp_secret = ?, totp_enabled_at = ? WHERE id = ?")
                .bind(enc)
                .bind(&created)
                .bind(id)
                .execute(&mut *tx)
                .await
                .map_err(|x| e(id, x.to_string()))?;
        }
        if let Some(codes) = u.get("recovery_codes").and_then(Value::as_array) {
            let keys = state
                .keys
                .as_deref()
                .ok_or("ACCOUNT_SECRETS_KEY is required to seed recovery_codes")?;
            for code in codes.iter().filter_map(Value::as_str) {
                sqlx::query(
                    "INSERT INTO recovery_codes (user_id, code_hash, created_at) VALUES (?, ?, ?)",
                )
                .bind(id)
                .bind(keys.hash_code("recovery", &crypto::normalize_code(code)))
                .bind(&created)
                .execute(&mut *tx)
                .await
                .map_err(|x| e(id, x.to_string()))?;
            }
        }
        crate::auth::record_consent(&mut tx, id, &state.config.privacy_policy_version)
            .await
            .map_err(|x| x.to_string())?;
        tx.commit().await.map_err(|x| x.to_string())?;
        counts[0] += 1;
    }
    for s in items(doc, "sectors") {
        let id = str_of(s, "id")?;
        let data = parse_sector(s).map_err(|x| e(id, x.problem().to_string()))?;
        let mut tx = state
            .pool
            .begin_with("BEGIN IMMEDIATE")
            .await
            .map_err(|x| x.to_string())?;
        insert_sector(&mut tx, id, &data, &time::now())
            .await
            .map_err(|x| x.to_string())?;
        for c in s
            .get("coordinator_ids")
            .and_then(Value::as_array)
            .into_iter()
            .flatten()
            .filter_map(Value::as_str)
        {
            sqlx::query(
                "INSERT OR IGNORE INTO sector_coordinators (sector_id, user_id) VALUES (?, ?)",
            )
            .bind(id)
            .bind(c)
            .execute(&mut *tx)
            .await
            .map_err(|x| e(id, x.to_string()))?;
        }
        crate::geo::recompute_sectors(&mut tx)
            .await
            .map_err(|x| x.to_string())?;
        tx.commit().await.map_err(|x| x.to_string())?;
        counts[1] += 1;
    }
    for (key, slot) in [
        ("nests", 2),
        ("observations", 3),
        ("nest_visits", 4),
        ("nest_chicks", 5),
    ] {
        for item in items(doc, key) {
            let (author, body) = entity_body(item)?;
            let mut conn = state.pool.acquire().await.map_err(|x| x.to_string())?;
            let actor = load_actor(&mut conn, &author)
                .await
                .map_err(|x| x.to_string())?
                .ok_or(format!("unknown author {author}"))?;
            drop(conn);
            let res = match key {
                "nests" => nests::write(state, &actor, &body, None).await,
                "observations" => observations::write(state, &actor, &body).await,
                "nest_visits" => nests::write_child(state, &actor, Child::Visit, &body).await,
                _ => nests::write_child(state, &actor, Child::Chick, &body).await,
            };
            match res {
                Ok((_, Outcome::Applied)) => counts[slot] += 1,
                Ok((_, Outcome::Stale)) => {}
                Err(err) => {
                    return Err(e(
                        &format!("{key} {}", body["id"]),
                        err.problem().to_string(),
                    ));
                }
            }
        }
    }
    for v in items(doc, "votes") {
        let now = time::now();
        sqlx::query("INSERT OR REPLACE INTO votes (observation_id, voter_id, value, created_at, updated_at) VALUES (?1, ?2, ?3, ?4, ?4)")
            .bind(str_of(v, "observation_id")?)
            .bind(str_of(v, "voter_id")?)
            .bind(v.get("value").and_then(Value::as_i64).ok_or("missing value")?)
            .bind(now)
            .execute(&state.pool)
            .await
            .map_err(|x| e("vote", x.to_string()))?;
        counts[6] += 1;
    }
    for v in items(doc, "endorsements") {
        sqlx::query("INSERT OR IGNORE INTO endorsements (user_id, endorser_id, created_at) VALUES (?, ?, ?)")
            .bind(str_of(v, "user_id")?)
            .bind(str_of(v, "endorser_id")?)
            .bind(time::now())
            .execute(&state.pool)
            .await
            .map_err(|x| e("endorsement", x.to_string()))?;
        counts[7] += 1;
    }
    Ok(format!(
        "seeded users={} sectors={} nests={} observations={} nest_visits={} nest_chicks={} votes={} endorsements={}",
        counts[0], counts[1], counts[2], counts[3], counts[4], counts[5], counts[6], counts[7]
    ))
}

pub async fn load_photos(
    state: &AppState,
    doc: &Value,
    base: &std::path::Path,
) -> Result<usize, String> {
    use crate::media::jpeg::{Role, sanitize};
    use crate::photos::{full_key, thumb_key};
    use crate::trash::{Kind, bump_parent};
    let mut loaded = 0;
    for p in items(doc, "photos") {
        let id = str_of(p, "id")?;
        let file = str_of(p, "file")?;
        let author = str_of(p, "author_id")?;
        let raw = std::fs::read(base.join(file)).map_err(|e| format!("photo {id}: {file}: {e}"))?;
        let full = sanitize(&raw, Role::Image).map_err(|e| format!("photo {id}: {}", e.detail))?;
        let thumb = image::load_from_memory(&full.bytes)
            .map_err(|e| e.to_string())?
            .thumbnail(400, 400)
            .to_rgb8();
        let mut thumb_jpeg = Vec::new();
        image::codecs::jpeg::JpegEncoder::new_with_quality(&mut thumb_jpeg, 80)
            .encode_image(&thumb)
            .map_err(|e| e.to_string())?;
        let thumb = sanitize(&thumb_jpeg, Role::Thumb).map_err(|e| e.detail)?;
        state
            .photos
            .put(&full_key(id), full.bytes.clone().into())
            .await?;
        state.photos.put(&thumb_key(id), thumb.bytes.into()).await?;
        let created = p
            .get("created_at")
            .and_then(Value::as_str)
            .map_or_else(time::now, str::to_string);
        let mut tx = state.pool.begin().await.map_err(|e| e.to_string())?;
        sqlx::query("INSERT OR REPLACE INTO photos (id, observation_id, nest_id, author_id, width, height, bytes, created_at) VALUES (?, ?, ?, ?, ?, ?, ?, ?)")
            .bind(id)
            .bind(p.get("observation_id").and_then(Value::as_str))
            .bind(p.get("nest_id").and_then(Value::as_str))
            .bind(author)
            .bind(i64::from(full.width))
            .bind(i64::from(full.height))
            .bind(full.bytes.len() as i64)
            .bind(created)
            .execute(&mut *tx)
            .await
            .map_err(|e| e.to_string())?;
        bump_parent(&mut tx, Kind::Photo, id)
            .await
            .map_err(|e| e.to_string())?;
        tx.commit().await.map_err(|e| e.to_string())?;
        loaded += 1;
    }
    Ok(loaded)
}
