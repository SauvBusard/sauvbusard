use super::crypto::{self, AccountKeys};
use super::password;
use crate::app::AppState;
use crate::db;
use crate::domain::time;
use crate::error::{ApiError, ApiResult};
use crate::photos::PhotoStore;
use crate::trash::{Files, remove_files};
use chrono::{DateTime, Duration, Utc};
use serde_json::{Value, json};
use sqlx::{Row, SqliteConnection, SqlitePool};

pub const RECOVERY_CODE_COUNT: usize = 10;
const MFA_FAILURE_LIMIT: i64 = 10;
const MFA_FAILURE_WINDOW_H: i64 = 1;
const MFA_LOCK_MIN: i64 = 15;
const MFA_LOCK_MAX_MIN: i64 = 24 * 60;

pub fn mfa_lock_minutes(previous_lockouts: i64) -> i64 {
    let factor = 4_i64.saturating_pow(previous_lockouts.clamp(0, 6) as u32);
    (MFA_LOCK_MIN * factor).min(MFA_LOCK_MAX_MIN)
}
const RECOVER_FAILURE_LIMIT: i64 = 5;
const RECOVER_LOCK_H: i64 = 1;
pub const RESET_CODE_TTL_MIN: i64 = 30;

impl AppState {
    pub fn keys(&self) -> ApiResult<&AccountKeys> {
        self.keys
            .as_deref()
            .ok_or_else(|| ApiError::internal("ACCOUNT_SECRETS_KEY is not configured"))
    }
}

pub fn blocked(status: &str) -> Option<ApiError> {
    match status {
        "rejected" => Some(ApiError::forbidden("account_rejected")),
        "suspended" => Some(ApiError::forbidden("account_suspended")),
        _ => None,
    }
}

pub fn session_blocked(status: &str) -> Option<ApiError> {
    (status == "suspended").then(|| ApiError::forbidden("account_suspended"))
}

pub async fn blocked_for(
    conn: &mut SqliteConnection,
    user_id: &str,
    status: &str,
) -> Result<Option<ApiError>, sqlx::Error> {
    let Some(err) = blocked(status) else {
        return Ok(None);
    };
    if status != "rejected" {
        return Ok(Some(err));
    }
    let reason: Option<String> = sqlx::query_scalar("SELECT status_reason FROM users WHERE id = ?")
        .bind(user_id)
        .fetch_optional(&mut *conn)
        .await?
        .flatten();
    Ok(Some(match reason.filter(|r| !r.trim().is_empty()) {
        Some(r) => err.detail(r),
        None => err,
    }))
}

pub async fn event(
    conn: &mut SqliteConnection,
    user_id: &str,
    kind: &str,
    actor_id: Option<&str>,
    at: &str,
) -> Result<(), sqlx::Error> {
    sqlx::query(
        "INSERT INTO account_events (id, user_id, kind, actor_id, at) VALUES (?, ?, ?, ?, ?)",
    )
    .bind(uuid::Uuid::now_v7().to_string())
    .bind(user_id)
    .bind(kind)
    .bind(actor_id)
    .bind(at)
    .execute(conn)
    .await?;
    Ok(())
}

pub async fn grade_event(
    conn: &mut SqliteConnection,
    user_id: &str,
    kind: &str,
    actor_id: &str,
    at: &str,
    role: &str,
) -> Result<(), sqlx::Error> {
    sqlx::query(
        "INSERT INTO account_events (id, user_id, kind, actor_id, at, target_type, target_id) VALUES (?, ?, ?, ?, ?, 'grade', ?)",
    )
    .bind(uuid::Uuid::now_v7().to_string())
    .bind(user_id)
    .bind(kind)
    .bind(actor_id)
    .bind(at)
    .bind(role)
    .execute(conn)
    .await?;
    Ok(())
}

pub async fn moderation_event(
    conn: &mut SqliteConnection,
    user_id: &str,
    kind: &str,
    actor_id: &str,
    at: &str,
    reason: &str,
    target: (&str, &str),
) -> Result<(), sqlx::Error> {
    sqlx::query(
        "INSERT INTO account_events (id, user_id, kind, actor_id, at, reason, target_type, target_id) VALUES (?, ?, ?, ?, ?, ?, ?, ?)",
    )
    .bind(uuid::Uuid::now_v7().to_string())
    .bind(user_id)
    .bind(kind)
    .bind(actor_id)
    .bind(at)
    .bind(reason)
    .bind(target.0)
    .bind(target.1)
    .execute(conn)
    .await?;
    Ok(())
}

pub async fn card_request_event(
    conn: &mut SqliteConnection,
    user_id: &str,
    actor_id: &str,
    at: &str,
    reason: &str,
) -> Result<(), sqlx::Error> {
    sqlx::query(
        "INSERT INTO account_events (id, user_id, kind, actor_id, at, membership_card_reason) VALUES (?, ?, 'membership_card_requested', ?, ?, ?)",
    )
    .bind(uuid::Uuid::now_v7().to_string())
    .bind(user_id)
    .bind(actor_id)
    .bind(at)
    .bind(reason)
    .execute(conn)
    .await?;
    Ok(())
}

pub async fn admin_event(
    conn: &mut SqliteConnection,
    actor: (&str, &str),
    action: &str,
    target: (&str, &str),
    detail: &Value,
    at: &str,
) -> Result<(), sqlx::Error> {
    sqlx::query(
        "INSERT INTO admin_events (id, actor_id, actor_pseudonym, action, target_type, target_id, detail, at)
         VALUES (?, ?, ?, ?, ?, ?, ?, ?)",
    )
    .bind(uuid::Uuid::now_v7().to_string())
    .bind(actor.0)
    .bind(actor.1)
    .bind(action)
    .bind(target.0)
    .bind(target.1)
    .bind(detail.to_string())
    .bind(at)
    .execute(conn)
    .await?;
    Ok(())
}

pub async fn revoke_all_families(
    conn: &mut SqliteConnection,
    user_id: &str,
    at: &str,
) -> Result<(), sqlx::Error> {
    sqlx::query(
        "UPDATE refresh_tokens SET revoked_at = ? WHERE user_id = ? AND revoked_at IS NULL",
    )
    .bind(at)
    .bind(user_id)
    .execute(&mut *conn)
    .await?;
    super::pat::revoke_all(conn, user_id, at).await?;
    crate::push::remove_all(conn, user_id).await?;
    Ok(())
}

pub async fn revoke_other_families(
    conn: &mut SqliteConnection,
    user_id: &str,
    keep_family: &str,
    at: &str,
) -> Result<(), sqlx::Error> {
    sqlx::query(
        "UPDATE refresh_tokens SET revoked_at = ? WHERE user_id = ? AND family_id != ? AND revoked_at IS NULL",
    )
    .bind(at)
    .bind(user_id)
    .bind(keep_family)
    .execute(conn)
    .await?;
    Ok(())
}

pub async fn new_recovery_codes(
    state: &AppState,
    conn: &mut SqliteConnection,
    user_id: &str,
    at: &str,
) -> ApiResult<Vec<String>> {
    let keys = state.keys()?;
    sqlx::query("DELETE FROM recovery_codes WHERE user_id = ?")
        .bind(user_id)
        .execute(&mut *conn)
        .await?;
    let mut codes = Vec::with_capacity(RECOVERY_CODE_COUNT);
    while codes.len() < RECOVERY_CODE_COUNT {
        let code = crypto::new_recovery_code();
        if codes.contains(&code) {
            continue;
        }
        sqlx::query("INSERT INTO recovery_codes (user_id, code_hash, created_at) VALUES (?, ?, ?)")
            .bind(user_id)
            .bind(keys.hash_code("recovery", &crypto::normalize_code(&code)))
            .bind(at)
            .execute(&mut *conn)
            .await?;
        codes.push(code);
    }
    Ok(codes)
}

async fn consume_recovery_code(
    keys: &AccountKeys,
    conn: &mut SqliteConnection,
    user_id: &str,
    normalized: &str,
    at: &str,
) -> Result<bool, sqlx::Error> {
    let rows =
        sqlx::query("SELECT code_hash FROM recovery_codes WHERE user_id = ? AND used_at IS NULL")
            .bind(user_id)
            .fetch_all(&mut *conn)
            .await?;
    let mut found: Option<String> = None;
    for row in &rows {
        let hash: String = row.get("code_hash");
        if keys.code_matches("recovery", normalized, &hash) {
            found = Some(hash);
        }
    }
    let Some(hash) = found else {
        return Ok(false);
    };
    let updated = sqlx::query(
        "UPDATE recovery_codes SET used_at = ? WHERE user_id = ? AND code_hash = ? AND used_at IS NULL",
    )
    .bind(at)
    .bind(user_id)
    .bind(hash)
    .execute(conn)
    .await?;
    Ok(updated.rows_affected() == 1)
}

pub fn retry_in(until: &str, now: DateTime<Utc>) -> Option<u64> {
    let until = time::parse(until)?;
    (until > now).then(|| (until - now).num_seconds().max(1) as u64)
}

#[derive(Clone, Copy, PartialEq, Eq)]
pub enum FactorMode {
    Login,
    Enrol,
}

pub async fn check_second_factor(
    state: &AppState,
    conn: &mut SqliteConnection,
    user_id: &str,
    code: &str,
    mode: FactorMode,
) -> ApiResult<bool> {
    let keys = state.keys()?;
    let now = state.clock.now();
    let at = time::fmt(now);
    let row = sqlx::query(
        "SELECT totp_secret, totp_pending_secret, totp_last_step, mfa_failures, mfa_failures_since, mfa_locked_until, mfa_lockouts FROM users WHERE id = ?",
    )
    .bind(user_id)
    .fetch_one(&mut *conn)
    .await?;
    if let Some(wait) = row
        .get::<Option<String>, _>("mfa_locked_until")
        .and_then(|u| retry_in(&u, now))
    {
        return Err(ApiError::locked("mfa_locked", wait));
    }
    let normalized = crypto::normalize_code(code);
    let stored = match mode {
        FactorMode::Login => row.get::<Option<String>, _>("totp_secret"),
        FactorMode::Enrol => row.get::<Option<String>, _>("totp_pending_secret"),
    };
    let last_step: Option<i64> = row.get("totp_last_step");
    let mut ok = false;
    if normalized.len() == 6 && normalized.bytes().all(|b| b.is_ascii_digit()) {
        let secret = stored.and_then(|s| keys.decrypt(user_id, &s));
        if let Some(step) =
            secret.and_then(|s| crypto::totp_match(&s, &normalized, now.timestamp(), last_step))
        {
            let updated = sqlx::query(
                "UPDATE users SET totp_last_step = ?1 WHERE id = ?2 AND (totp_last_step IS NULL OR totp_last_step < ?1)",
            )
            .bind(step)
            .bind(user_id)
            .execute(&mut *conn)
            .await?;
            ok = updated.rows_affected() == 1;
        }
    } else if mode == FactorMode::Login && normalized.len() == 12 {
        ok = consume_recovery_code(keys, conn, user_id, &normalized, &at).await?;
    }
    if ok {
        sqlx::query(
            "UPDATE users SET mfa_failures = 0, mfa_failures_since = NULL, mfa_locked_until = NULL, mfa_lockouts = 0 WHERE id = ?",
        )
        .bind(user_id)
        .execute(&mut *conn)
        .await?;
        return Ok(true);
    }
    let since = row
        .get::<Option<String>, _>("mfa_failures_since")
        .and_then(|s| time::parse(&s));
    let fresh = since.is_none_or(|s| s + Duration::hours(MFA_FAILURE_WINDOW_H) <= now);
    let mut failures = if fresh {
        1
    } else {
        row.get::<i64, _>("mfa_failures") + 1
    };
    let mut since_s = if fresh {
        Some(at.clone())
    } else {
        since.map(time::fmt)
    };
    let mut locked: Option<String> = None;
    if failures >= MFA_FAILURE_LIMIT {
        failures = 0;
        since_s = None;
        locked = Some(time::fmt(
            now + Duration::minutes(mfa_lock_minutes(row.get::<i64, _>("mfa_lockouts"))),
        ));
    }
    sqlx::query(
        "UPDATE users SET mfa_failures = ?1, mfa_failures_since = ?2, mfa_locked_until = COALESCE(?3, mfa_locked_until), mfa_lockouts = mfa_lockouts + (?3 IS NOT NULL) WHERE id = ?4",
    )
    .bind(failures)
    .bind(since_s)
    .bind(locked)
    .bind(user_id)
    .execute(conn)
    .await?;
    Ok(false)
}

pub async fn check_password(state: &AppState, user_id: &str, password: String) -> ApiResult<()> {
    let hash: Option<String> = sqlx::query_scalar("SELECT password_hash FROM users WHERE id = ?")
        .bind(user_id)
        .fetch_optional(&state.pool)
        .await?;
    if let Some(h) = hash
        && password::verify(password, h).await
    {
        return Ok(());
    }
    Err(ApiError::unauthorized("invalid_credentials"))
}

pub async fn totp_enabled(conn: &mut SqliteConnection, user_id: &str) -> Result<bool, sqlx::Error> {
    let v: Option<String> = sqlx::query_scalar("SELECT totp_enabled_at FROM users WHERE id = ?")
        .bind(user_id)
        .fetch_one(conn)
        .await?;
    Ok(v.is_some())
}

pub async fn confirm_identity(
    state: &AppState,
    user_id: &str,
    password: String,
    code: Option<&str>,
    require_code: bool,
) -> ApiResult<()> {
    check_password(state, user_id, password).await?;
    let mut tx = state.pool.begin_with("BEGIN IMMEDIATE").await?;
    if require_code || totp_enabled(&mut tx, user_id).await? {
        let Some(code) = code else {
            return Err(ApiError::unauthorized("mfa_invalid"));
        };
        let ok = check_second_factor(state, &mut tx, user_id, code, FactorMode::Login).await?;
        tx.commit().await?;
        if !ok {
            return Err(ApiError::unauthorized("mfa_invalid"));
        }
    }
    Ok(())
}

pub async fn issue_reset_code(
    state: &AppState,
    conn: &mut SqliteConnection,
    user_id: &str,
    actor: (&str, &str),
) -> ApiResult<(String, String)> {
    let keys = state.keys()?;
    let now = state.clock.now();
    let at = time::fmt(now);
    let expires = time::fmt(now + Duration::minutes(RESET_CODE_TTL_MIN));
    let code = crypto::new_reset_code();
    sqlx::query(
        "INSERT OR REPLACE INTO reset_codes (user_id, code_hash, issued_by, issued_at, expires_at) VALUES (?, ?, ?, ?, ?)",
    )
    .bind(user_id)
    .bind(keys.hash_code("reset", &crypto::normalize_code(&code)))
    .bind(actor.0)
    .bind(&at)
    .bind(&expires)
    .execute(&mut *conn)
    .await?;
    event(conn, user_id, "reset_code_issued", Some(actor.0), &at).await?;
    admin_event(
        conn,
        actor,
        "reset_code_issued",
        ("user", user_id),
        &json!({}),
        &at,
    )
    .await?;
    Ok((code, expires))
}

pub async fn reset_totp(
    state: &AppState,
    conn: &mut SqliteConnection,
    user_id: &str,
    actor: (&str, &str),
) -> Result<(), sqlx::Error> {
    let at = state.clock.stamp();
    sqlx::query(
        "UPDATE users SET totp_secret = NULL, totp_pending_secret = NULL, totp_enabled_at = NULL, totp_last_step = NULL,
         mfa_failures = 0, mfa_failures_since = NULL, mfa_locked_until = NULL, mfa_lockouts = 0, updated_at = ? WHERE id = ?",
    )
    .bind(&at)
    .bind(user_id)
    .execute(&mut *conn)
    .await?;
    revoke_all_families(conn, user_id, &at).await?;
    event(conn, user_id, "mfa_reset_by_admin", Some(actor.0), &at).await?;
    admin_event(conn, actor, "mfa_reset", ("user", user_id), &json!({}), &at).await
}

pub struct NewUser<'a> {
    pub id: &'a str,
    pub pseudonym: &'a str,
    pub display_name: Option<&'a str>,
    pub password_hash: &'a str,
    pub role: &'a str,
    pub status: &'a str,
    pub registration_note: Option<&'a str>,
    pub membership_card_state: &'a str,
    pub created_at: &'a str,
}

pub async fn insert_user(conn: &mut SqliteConnection, u: &NewUser<'_>) -> Result<(), sqlx::Error> {
    let decided = (u.status != "pending").then_some(u.created_at);
    sqlx::query(
        "INSERT INTO users (id, pseudonym, display_name, password_hash, role, status, status_changed_at, registration_note, locale, created_at, updated_at, last_seen_at, membership_card_state)
         VALUES (?1, ?2, ?3, ?4, ?5, ?6, ?7, ?8, 'fr', ?9, ?9, ?9, ?10)",
    )
    .bind(u.id)
    .bind(u.pseudonym)
    .bind(u.display_name)
    .bind(u.password_hash)
    .bind(u.role)
    .bind(u.status)
    .bind(decided)
    .bind(u.registration_note)
    .bind(u.created_at)
    .bind(u.membership_card_state)
    .execute(conn)
    .await?;
    Ok(())
}

pub async fn pseudonym_taken(
    conn: &mut SqliteConnection,
    pseudonym: &str,
    except_id: &str,
) -> Result<bool, sqlx::Error> {
    let n = sqlx::query_scalar!(
        r#"SELECT COUNT(*) AS "n!: i64" FROM users WHERE pseudonym = ? AND id != ?"#,
        pseudonym,
        except_id
    )
    .fetch_one(conn)
    .await?;
    Ok(n > 0)
}

pub async fn email_taken(
    conn: &mut SqliteConnection,
    email: &str,
    except_id: &str,
) -> Result<bool, sqlx::Error> {
    let n: i64 = sqlx::query_scalar("SELECT COUNT(*) FROM users WHERE email = ? AND id != ?")
        .bind(email)
        .bind(except_id)
        .fetch_one(conn)
        .await?;
    Ok(n > 0)
}

pub async fn set_identity(
    conn: &mut SqliteConnection,
    user_id: &str,
    who: &super::Identity,
) -> Result<(), sqlx::Error> {
    sqlx::query("UPDATE users SET first_name = ?, last_name = ?, email = ? WHERE id = ?")
        .bind(&who.first_name)
        .bind(&who.last_name)
        .bind(&who.email)
        .bind(user_id)
        .execute(conn)
        .await?;
    Ok(())
}

pub async fn other_active_admins(
    conn: &mut SqliteConnection,
    user_id: &str,
) -> Result<i64, sqlx::Error> {
    sqlx::query_scalar!(
        r#"SELECT COUNT(*) AS "n!: i64" FROM users WHERE role = 'admin' AND status = 'active' AND id != ? AND deletion_due_at IS NULL"#,
        user_id
    )
    .fetch_one(conn)
    .await
}

pub async fn recover_lock_state(
    conn: &mut SqliteConnection,
    user_id: &str,
    now: DateTime<Utc>,
    failure: bool,
) -> Result<(), sqlx::Error> {
    if failure {
        let row = sqlx::query("SELECT recover_failures FROM users WHERE id = ?")
            .bind(user_id)
            .fetch_one(&mut *conn)
            .await?;
        let failures = row.get::<i64, _>("recover_failures") + 1;
        if failures >= RECOVER_FAILURE_LIMIT {
            sqlx::query(
                "UPDATE users SET recover_failures = 0, recover_locked_until = ? WHERE id = ?",
            )
            .bind(time::fmt(now + Duration::hours(RECOVER_LOCK_H)))
            .bind(user_id)
            .execute(conn)
            .await?;
        } else {
            sqlx::query("UPDATE users SET recover_failures = ? WHERE id = ?")
                .bind(failures)
                .bind(user_id)
                .execute(conn)
                .await?;
        }
    } else {
        sqlx::query(
            "UPDATE users SET recover_failures = 0, recover_locked_until = NULL WHERE id = ?",
        )
        .bind(user_id)
        .execute(conn)
        .await?;
    }
    Ok(())
}

pub async fn trash_content(
    conn: &mut SqliteConnection,
    user_id: &str,
    at: &str,
) -> Result<(), sqlx::Error> {
    for table in [
        "nests",
        "observations",
        "nest_visits",
        "nest_chicks",
        "field_days",
    ] {
        let ids: Vec<String> = sqlx::query_scalar(sqlx::AssertSqlSafe(format!(
            "SELECT id FROM {table} WHERE author_id = ? AND deleted_at IS NULL"
        )))
        .bind(user_id)
        .fetch_all(&mut *conn)
        .await?;
        for id in ids {
            let seq = db::next_seq(&mut *conn).await?;
            sqlx::query(sqlx::AssertSqlSafe(format!(
                "UPDATE {table} SET deleted_at = ?, updated_at = ?, seq = ? WHERE id = ?"
            )))
            .bind(at)
            .bind(at)
            .bind(seq)
            .bind(id)
            .execute(&mut *conn)
            .await?;
        }
    }
    Ok(())
}

pub async fn restore_content(
    conn: &mut SqliteConnection,
    user_id: &str,
    trashed_at: &str,
    at: &str,
) -> Result<(), sqlx::Error> {
    for table in [
        "nests",
        "observations",
        "nest_visits",
        "nest_chicks",
        "field_days",
    ] {
        let ids: Vec<String> = sqlx::query_scalar(sqlx::AssertSqlSafe(format!(
            "SELECT id FROM {table} WHERE author_id = ? AND deleted_at = ?"
        )))
        .bind(user_id)
        .bind(trashed_at)
        .fetch_all(&mut *conn)
        .await?;
        for id in ids {
            let seq = db::next_seq(&mut *conn).await?;
            sqlx::query(sqlx::AssertSqlSafe(format!(
                "UPDATE {table} SET deleted_at = NULL, updated_at = ?, seq = ? WHERE id = ?"
            )))
            .bind(at)
            .bind(seq)
            .bind(id)
            .execute(&mut *conn)
            .await?;
        }
    }
    Ok(())
}

pub async fn erase_user(
    pool: &SqlitePool,
    store: &dyn PhotoStore,
    user_id: &str,
    mode: &str,
) -> Result<(), sqlx::Error> {
    let mut tx = pool.begin_with("BEGIN IMMEDIATE").await?;
    let mut files = Files::default();
    let card_key: Option<String> =
        sqlx::query_scalar("SELECT membership_card_key FROM users WHERE id = ?")
            .bind(user_id)
            .fetch_optional(&mut *tx)
            .await?
            .flatten();
    if mode == "delete" {
        for (table, out) in [("photos", &mut files.photos), ("videos", &mut files.videos)] {
            *out = sqlx::query_scalar(sqlx::AssertSqlSafe(format!(
                "SELECT id FROM {table} WHERE author_id = ?1
                 OR observation_id IN (SELECT id FROM observations WHERE author_id = ?1)
                 OR nest_id IN (SELECT id FROM nests WHERE author_id = ?1)"
            )))
            .bind(user_id)
            .fetch_all(&mut *tx)
            .await?;
        }
        for table in [
            "videos",
            "photos",
            "nest_visits",
            "nest_chicks",
            "observations",
            "nests",
            "field_days",
        ] {
            sqlx::query(sqlx::AssertSqlSafe(format!(
                "DELETE FROM {table} WHERE author_id = ?"
            )))
            .bind(user_id)
            .execute(&mut *tx)
            .await?;
        }
    }
    sqlx::query("UPDATE field_days SET notes = '', updated_by = NULL WHERE author_id = ?")
        .bind(user_id)
        .execute(&mut *tx)
        .await?;
    sqlx::query("UPDATE field_days SET updated_by = NULL WHERE updated_by = ?")
        .bind(user_id)
        .execute(&mut *tx)
        .await?;
    sqlx::query(
        "DELETE FROM nest_farmer_contacts WHERE nest_id IN (SELECT id FROM nests WHERE author_id = ?)",
    )
    .bind(user_id)
    .execute(&mut *tx)
    .await?;
    sqlx::query("DELETE FROM users WHERE id = ?")
        .bind(user_id)
        .execute(&mut *tx)
        .await?;
    crate::history::anonymise(&mut tx, user_id).await?;
    tx.commit().await?;
    remove_files(store, &files).await;
    if let Some(key) = card_key {
        remove_card(store, &key).await;
    }
    Ok(())
}

pub async fn remove_card(store: &dyn PhotoStore, key: &str) {
    if store.delete(key).await.is_err() {
        tracing::warn!("membership card object not deleted, the daily sweep will retry");
    }
}
