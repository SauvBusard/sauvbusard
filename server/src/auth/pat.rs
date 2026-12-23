use super::accounts::blocked_for;
use super::token::hash_refresh;
use crate::app::AppState;
use crate::domain::actor::{Actor, load_actor};
use crate::domain::time;
use crate::error::ApiError;
use base64::Engine;
use base64::engine::general_purpose::URL_SAFE_NO_PAD;
use chrono::Duration;
use sqlx::{Row, SqliteConnection};

pub const PREFIX: &str = "sbp_";
pub const MAX_ACTIVE: i64 = 5;
const LAST_USED_STEP: Duration = Duration::hours(1);

pub fn new_secret() -> String {
    use rand::TryRng;
    let mut bytes = [0u8; 32];
    rand::rngs::SysRng
        .try_fill_bytes(&mut bytes)
        .expect("operating system random source");
    format!("{PREFIX}{}", URL_SAFE_NO_PAD.encode(bytes))
}

pub fn hash(secret: &str) -> String {
    hash_refresh(secret)
}

pub async fn revoke_all(
    conn: &mut SqliteConnection,
    account_id: &str,
    at: &str,
) -> Result<u64, sqlx::Error> {
    Ok(sqlx::query(
        "UPDATE personal_tokens SET revoked_at = ? WHERE account_id = ? AND revoked_at IS NULL",
    )
    .bind(at)
    .bind(account_id)
    .execute(conn)
    .await?
    .rows_affected())
}

pub async fn authenticate(state: &AppState, presented: &str) -> Result<Actor, ApiError> {
    let now = state.clock.now();
    let mut conn = state.pool.acquire().await?;
    let row = sqlx::query(
        "SELECT id, account_id, last_used_at FROM personal_tokens WHERE token_hash = ? AND revoked_at IS NULL AND expires_at > ?",
    )
    .bind(hash(presented))
    .bind(time::fmt(now))
    .fetch_optional(&mut *conn)
    .await?
    .ok_or_else(|| ApiError::unauthorized("unauthorized"))?;
    let account: String = row.get("account_id");
    let user = sqlx::query("SELECT status, deletion_due_at FROM users WHERE id = ?")
        .bind(&account)
        .fetch_optional(&mut *conn)
        .await?
        .ok_or_else(|| ApiError::unauthorized("unauthorized"))?;
    let status: String = user.get("status");
    if let Some(err) = blocked_for(&mut conn, &account, &status).await? {
        return Err(err);
    }
    if user.get::<Option<String>, _>("deletion_due_at").is_some() {
        return Err(ApiError::forbidden("account_deletion_pending"));
    }
    if status != "active" {
        return Err(ApiError::forbidden("account_pending"));
    }
    let mut actor = load_actor(&mut conn, &account)
        .await?
        .ok_or_else(|| ApiError::unauthorized("unauthorized"))?;
    actor.via = "token";
    let stale = row
        .get::<Option<String>, _>("last_used_at")
        .and_then(|t| time::parse(&t))
        .is_none_or(|t| t <= now - LAST_USED_STEP);
    if stale {
        sqlx::query("UPDATE personal_tokens SET last_used_at = ? WHERE id = ?")
            .bind(time::fmt(now))
            .bind(row.get::<String, _>("id"))
            .execute(&mut *conn)
            .await?;
    }
    Ok(actor)
}
