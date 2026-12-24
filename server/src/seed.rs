use crate::app::AppState;
use crate::auth::{accounts, crypto, password, valid_password, valid_pseudonym};
use crate::domain::actor::load_actor;
use crate::domain::field_days;
use crate::domain::nests::{self, Child};
use crate::domain::observations::{self, Outcome};
use crate::domain::time;
use crate::media::jpeg::{Role, sanitize};
use crate::photos::{full_key, membership_card_key, thumb_key};
use crate::routes::admin::{insert_sector, parse_sector};
use crate::trash::{Kind, bump_parent};
use serde_json::{Map, Value};
use std::path::Path;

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

async fn seed_card(state: &AppState, id: &str, card: &Value, base: &Path) -> Result<(), String> {
    let e = |x: String| format!("membership_card of {id}: {x}");
    let card_state = str_of(card, "state").map_err(e)?;
    if ![
        "not_required",
        "missing",
        "submitted",
        "verified",
        "requested",
    ]
    .contains(&card_state)
    {
        return Err(e("invalid state".into()));
    }
    let reason = card.get("resubmit_reason").and_then(Value::as_str);
    if reason.is_some_and(|r| !["unreadable", "invalid", "expired"].contains(&r)) {
        return Err(e("invalid resubmit_reason".into()));
    }
    let current: Option<(String, Option<String>)> =
        sqlx::query_as("SELECT membership_card_state, membership_card_key FROM users WHERE id = ?")
            .bind(id)
            .fetch_optional(&state.pool)
            .await
            .map_err(|x| x.to_string())?;
    match current {
        Some((s, None)) if s == "not_required" => {}
        _ => return Ok(()),
    }
    let (mut key, mut bytes) = (None, None);
    if let Some(file) = card.get("file").and_then(Value::as_str) {
        let path = base.join(file);
        let raw = std::fs::read(&path).map_err(|x| e(format!("{}: {x}", path.display())))?;
        let clean = tokio::task::spawn_blocking(move || sanitize(&raw, Role::Image))
            .await
            .map_err(|x| x.to_string())?
            .map_err(|x| e(x.detail))?;
        let k = membership_card_key();
        bytes = Some(clean.bytes.len() as i64);
        state.photos.put(&k, clean.bytes.into()).await.map_err(e)?;
        key = Some(k);
    } else if !matches!(card_state, "not_required" | "missing" | "requested") {
        return Err(e("file is required for this state".into()));
    }
    let submitted_at = stamp(card, "submitted_at").or_else(|| key.is_some().then(time::now));
    let verified_by = card.get("verified_by").and_then(Value::as_str);
    sqlx::query(
        "UPDATE users SET membership_card_state = ?, membership_card_key = ?, membership_card_bytes = ?,
         membership_card_submitted_at = ?, membership_card_resubmit_reason = ?, membership_card_requested_at = ?,
         membership_card_verified_at = ?, membership_card_verified_by = ? WHERE id = ?",
    )
    .bind(card_state)
    .bind(key)
    .bind(bytes)
    .bind(submitted_at)
    .bind(reason)
    .bind(stamp(card, "requested_at"))
    .bind(stamp(card, "verified_at"))
    .bind(verified_by)
    .bind(id)
    .execute(&state.pool)
    .await
    .map_err(|x| x.to_string())?;
    Ok(())
}

pub async fn run(state: &AppState, doc: &Value) -> Result<String, String> {
    run_in(state, doc, Path::new(".")).await
}

fn stamp(v: &Value, key: &str) -> Option<String> {
    v.get(key).and_then(Value::as_str).and_then(time::normalize)
}

pub async fn run_in(state: &AppState, doc: &Value, base: &Path) -> Result<String, String> {
    let e = |ctx: &str, err: String| format!("{ctx}: {err}");
    let mut counts = [0usize; 11];
    for u in items(doc, "users") {
        let id = str_of(u, "id")?;
        let pseudonym = str_of(u, "pseudonym")?;
        let pwd = str_of(u, "password")?;
        let role = u.get("role").and_then(Value::as_str).unwrap_or("observer");
        let status = u.get("status").and_then(Value::as_str).unwrap_or("active");
        if !valid_pseudonym(pseudonym)
            || !valid_password(pwd)
            || crate::domain::actor::Role::from_code(role).is_none()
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
                membership_card_state: "not_required",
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
        if u.get("staff").and_then(Value::as_bool) == Some(true) {
            sqlx::query("UPDATE users SET staff = 1 WHERE id = ?")
                .bind(id)
                .execute(&mut *tx)
                .await
                .map_err(|x| e(id, x.to_string()))?;
        }
        if let Some(v) = u.get("national_volunteer_id") {
            let v = crate::exports::national::volunteer_id(v)
                .map_err(|_| format!("invalid national_volunteer_id for {id}"))?;
            sqlx::query("UPDATE users SET national_volunteer_id = ? WHERE id = ?")
                .bind(v)
                .bind(id)
                .execute(&mut *tx)
                .await
                .map_err(|x| e(id, x.to_string()))?;
        }
        if let Some(changed) = stamp(u, "status_changed_at") {
            sqlx::query("UPDATE users SET status_changed_at = ? WHERE id = ?")
                .bind(changed)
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
        let consent = u
            .get("consent_version")
            .and_then(Value::as_str)
            .unwrap_or(&state.config.privacy_policy_version);
        crate::auth::record_consent(&mut tx, id, consent)
            .await
            .map_err(|x| x.to_string())?;
        let terms = u
            .get("terms_version")
            .and_then(Value::as_str)
            .unwrap_or(&state.config.terms_version);
        crate::routes::reports::record_terms(&mut tx, id, terms, &created)
            .await
            .map_err(|x| x.to_string())?;
        tx.commit().await.map_err(|x| x.to_string())?;
        counts[0] += 1;
    }
    for u in items(doc, "users") {
        if let Some(card) = u.get("membership_card") {
            seed_card(state, str_of(u, "id")?, card, base).await?;
        }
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
        ("field_days", 10),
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
                "field_days" => field_days::write(state, &actor, &body).await,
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
    for p in items(doc, "photos") {
        let id = str_of(p, "id")?;
        let file = base.join(str_of(p, "file")?);
        let raw =
            std::fs::read(&file).map_err(|x| e(&file.display().to_string(), x.to_string()))?;
        let (full, thumb, width, height) = tokio::task::spawn_blocking(move || {
            let full = sanitize(&raw, Role::Image).map_err(|x| x.detail)?;
            let small = image::load_from_memory(&full.bytes)
                .map_err(|x| x.to_string())?
                .thumbnail(400, 400)
                .to_rgb8();
            let mut jpeg = Vec::new();
            image::codecs::jpeg::JpegEncoder::new_with_quality(&mut jpeg, 80)
                .encode_image(&small)
                .map_err(|x| x.to_string())?;
            let thumb = sanitize(&jpeg, Role::Thumb).map_err(|x| x.detail)?;
            Ok::<_, String>((full.bytes, thumb.bytes, full.width, full.height))
        })
        .await
        .map_err(|x| x.to_string())?
        .map_err(|x| e(id, x))?;
        let full_len = full.len();
        state
            .photos
            .put(&full_key(id), full.into())
            .await
            .map_err(|x| e(id, x))?;
        state
            .photos
            .put(&thumb_key(id), thumb.into())
            .await
            .map_err(|x| e(id, x))?;
        let mut tx = state
            .pool
            .begin_with("BEGIN IMMEDIATE")
            .await
            .map_err(|x| x.to_string())?;
        let done = sqlx::query("INSERT OR IGNORE INTO photos (id, observation_id, nest_id, author_id, width, height, bytes, created_at) VALUES (?, ?, ?, ?, ?, ?, ?, ?)")
            .bind(id)
            .bind(p.get("observation_id").and_then(Value::as_str))
            .bind(p.get("nest_id").and_then(Value::as_str))
            .bind(str_of(p, "author_id")?)
            .bind(i64::from(width))
            .bind(i64::from(height))
            .bind(full_len as i64)
            .bind(stamp(p, "created_at").unwrap_or_else(time::now))
            .execute(&mut *tx)
            .await
            .map_err(|x| e(id, x.to_string()))?;
        if done.rows_affected() > 0 {
            bump_parent(&mut tx, Kind::Photo, id)
                .await
                .map_err(|x| e(id, x.to_string()))?;
            counts[8] += 1;
        }
        tx.commit().await.map_err(|x| x.to_string())?;
    }
    for r in items(doc, "reports") {
        let id = str_of(r, "id")?;
        let done = sqlx::query("INSERT OR IGNORE INTO reports (id, reporter_id, target_type, target_id, target_author_id, reason, comment, status, created_at) VALUES (?, ?, ?, ?, ?, ?, ?, 'open', ?)")
            .bind(id)
            .bind(str_of(r, "reporter_id")?)
            .bind(str_of(r, "target_type")?)
            .bind(str_of(r, "target_id")?)
            .bind(r.get("target_author_id").and_then(Value::as_str))
            .bind(str_of(r, "reason")?)
            .bind(r.get("comment").and_then(Value::as_str))
            .bind(stamp(r, "created_at").unwrap_or_else(time::now))
            .execute(&state.pool)
            .await
            .map_err(|x| e(id, x.to_string()))?;
        counts[9] += done.rows_affected() as usize;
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
    if doc.get("national_template").and_then(Value::as_str) == Some("fixture") {
        let present: i64 = sqlx::query_scalar("SELECT COUNT(*) FROM national_templates")
            .fetch_one(&state.pool)
            .await
            .map_err(|x| x.to_string())?;
        if present == 0 {
            crate::exports::national::store_template(
                &state.pool,
                state.photos.as_ref(),
                crate::exports::national::fixture::workbook(),
                "modele_national_fictif.xlsx",
                None,
            )
            .await
            .map_err(|x| e("national_template", x.problem().to_string()))?;
        }
    }
    Ok(format!(
        "seeded users={} sectors={} nests={} observations={} nest_visits={} nest_chicks={} votes={} endorsements={} photos={} reports={} field_days={}",
        counts[0],
        counts[1],
        counts[2],
        counts[3],
        counts[4],
        counts[5],
        counts[6],
        counts[7],
        counts[8],
        counts[9],
        counts[10]
    ))
}
