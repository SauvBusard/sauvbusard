use crate::app::AppState;
use crate::auth::accounts::erase_user;
use crate::domain::time;
use crate::photos::PhotoStore;
use crate::trash::{Files, remove_files};
use chrono::{DateTime, Duration, Utc};
use sqlx::SqlitePool;

const INACTIVE_ACCOUNT_DAYS: i64 = 3 * 365;
const SOFT_DELETED_DAYS: i64 = 90;
const TOKEN_DAYS: i64 = 30;
const AUDIT_DAYS: i64 = 365;
const PENDING_ACCOUNT_DAYS: i64 = 30;
const REJECTED_ACCOUNT_DAYS: i64 = 30;
const SECURITY_EVENT_DAYS: i64 = 365;

#[derive(Debug, Default, PartialEq, Eq)]
pub struct Report {
    pub accounts: u64,
    pub observations: u64,
    pub nests: u64,
    pub visits: u64,
    pub chicks: u64,
    pub photos: u64,
    pub videos: u64,
    pub refresh_tokens: u64,
    pub audit: u64,
    pub pending_accounts: u64,
    pub rejected_accounts: u64,
    pub due_deletions: u64,
    pub reset_codes: u64,
    pub account_events: u64,
    pub admin_events: u64,
    pub reports: u64,
}

pub async fn purge(pool: &SqlitePool, photos: &dyn PhotoStore) -> Result<Report, String> {
    purge_at(pool, photos, Utc::now()).await
}

pub async fn purge_at(
    pool: &SqlitePool,
    photos: &dyn PhotoStore,
    now: DateTime<Utc>,
) -> Result<Report, String> {
    let e = |x: sqlx::Error| x.to_string();
    let before = |days: i64| time::fmt(now - Duration::days(days));
    let soft = before(SOFT_DELETED_DAYS);
    let mut report = Report::default();
    let mut tx = pool.begin_with("BEGIN IMMEDIATE").await.map_err(e)?;

    let mut max_seq: Option<i64> = None;
    for table in ["observations", "nests", "nest_visits", "nest_chicks"] {
        let seq: Option<i64> = sqlx::query_scalar(sqlx::AssertSqlSafe(format!(
            "SELECT MAX(seq) FROM {table} WHERE deleted_at IS NOT NULL AND deleted_at < ?"
        )))
        .bind(&soft)
        .fetch_one(&mut *tx)
        .await
        .map_err(e)?;
        max_seq = max_seq.max(seq);
    }

    let mut files = Files::default();
    for (table, out) in [("photos", &mut files.photos), ("videos", &mut files.videos)] {
        *out = sqlx::query_scalar(sqlx::AssertSqlSafe(format!(
            "SELECT id FROM {table}
             WHERE (deleted_at IS NOT NULL AND deleted_at < ?1)
                OR observation_id IN (SELECT id FROM observations WHERE deleted_at IS NOT NULL AND deleted_at < ?1)
                OR nest_id IN (SELECT id FROM nests WHERE deleted_at IS NOT NULL AND deleted_at < ?1)"
        )))
        .bind(&soft)
        .fetch_all(&mut *tx)
        .await
        .map_err(e)?;
    }

    let delete_soft = |table: &'static str| {
        sqlx::query(sqlx::AssertSqlSafe(format!(
            "DELETE FROM {table} WHERE deleted_at IS NOT NULL AND deleted_at < ?"
        )))
        .bind(soft.clone())
    };
    delete_soft("photos").execute(&mut *tx).await.map_err(e)?;
    delete_soft("videos").execute(&mut *tx).await.map_err(e)?;
    report.observations = delete_soft("observations")
        .execute(&mut *tx)
        .await
        .map_err(e)?
        .rows_affected();
    report.nests = delete_soft("nests")
        .execute(&mut *tx)
        .await
        .map_err(e)?
        .rows_affected();
    report.visits = delete_soft("nest_visits")
        .execute(&mut *tx)
        .await
        .map_err(e)?
        .rows_affected();
    report.chicks = delete_soft("nest_chicks")
        .execute(&mut *tx)
        .await
        .map_err(e)?
        .rows_affected();
    report.photos = files.photos.len() as u64;
    report.videos = files.videos.len() as u64;
    if let Some(seq) = max_seq {
        sqlx::query(
            "UPDATE sync_purge SET purged_through_seq = MAX(purged_through_seq, ?) WHERE id = 1",
        )
        .bind(seq)
        .execute(&mut *tx)
        .await
        .map_err(e)?;
    }

    sqlx::query(
        "DELETE FROM nest_farmer_contacts WHERE nest_id IN
         (SELECT n.id FROM nests n JOIN users u ON u.id = n.author_id WHERE u.last_seen_at < ?)",
    )
    .bind(before(INACTIVE_ACCOUNT_DAYS))
    .execute(&mut *tx)
    .await
    .map_err(e)?;

    report.accounts = sqlx::query("DELETE FROM users WHERE last_seen_at < ?")
        .bind(before(INACTIVE_ACCOUNT_DAYS))
        .execute(&mut *tx)
        .await
        .map_err(e)?
        .rows_affected();

    let tokens = before(TOKEN_DAYS);
    report.refresh_tokens = sqlx::query(
        "DELETE FROM refresh_tokens WHERE expires_at < ?1 OR (revoked_at IS NOT NULL AND revoked_at < ?1)",
    )
    .bind(&tokens)
    .execute(&mut *tx)
    .await
    .map_err(e)?
    .rows_affected();

    report.pending_accounts =
        sqlx::query("DELETE FROM users WHERE status = 'pending' AND created_at < ?")
            .bind(before(PENDING_ACCOUNT_DAYS))
            .execute(&mut *tx)
            .await
            .map_err(e)?
            .rows_affected();
    report.rejected_accounts =
        sqlx::query("DELETE FROM users WHERE status = 'rejected' AND status_changed_at < ?")
            .bind(before(REJECTED_ACCOUNT_DAYS))
            .execute(&mut *tx)
            .await
            .map_err(e)?
            .rows_affected();
    report.reset_codes = sqlx::query("DELETE FROM reset_codes WHERE expires_at < ?")
        .bind(time::fmt(now))
        .execute(&mut *tx)
        .await
        .map_err(e)?
        .rows_affected();
    report.account_events = sqlx::query("DELETE FROM account_events WHERE at < ?")
        .bind(before(SECURITY_EVENT_DAYS))
        .execute(&mut *tx)
        .await
        .map_err(e)?
        .rows_affected();
    report.admin_events = sqlx::query("DELETE FROM admin_events WHERE at < ?")
        .bind(before(AUDIT_DAYS))
        .execute(&mut *tx)
        .await
        .map_err(e)?
        .rows_affected();
    report.reports = sqlx::query("DELETE FROM reports WHERE status <> 'open' AND resolved_at < ?")
        .bind(before(crate::moderation::RESOLVED_RETENTION_DAYS))
        .execute(&mut *tx)
        .await
        .map_err(e)?
        .rows_affected();
    let due: Vec<(String, String)> = sqlx::query_as(
        "SELECT id, deletion_mode FROM users WHERE deletion_due_at IS NOT NULL AND deletion_due_at <= ?",
    )
    .bind(time::fmt(now))
    .fetch_all(&mut *tx)
    .await
    .map_err(e)?;

    report.audit = sqlx::query("DELETE FROM access_audit WHERE day < ?")
        .bind(before(AUDIT_DAYS)[..10].to_string())
        .execute(&mut *tx)
        .await
        .map_err(e)?
        .rows_affected();
    sqlx::query("INSERT OR REPLACE INTO server_state (key, value) VALUES ('last_purge_at', ?)")
        .bind(time::fmt(now))
        .execute(&mut *tx)
        .await
        .map_err(e)?;
    tx.commit().await.map_err(e)?;

    for (id, mode) in due {
        erase_user(pool, photos, &id, &mode).await.map_err(e)?;
        report.due_deletions += 1;
    }
    remove_files(photos, &files).await;
    tracing::info!(?report, "retention purge done");
    Ok(report)
}

pub fn spawn_daily(state: AppState) {
    tokio::spawn(async move {
        let mut tick = tokio::time::interval(std::time::Duration::from_secs(24 * 3600));
        loop {
            tick.tick().await;
            if let Err(e) = purge_at(&state.pool, state.photos.as_ref(), state.clock.now()).await {
                tracing::error!(error = %e, "retention purge failed");
            }
            if let Err(e) = crate::media::upload::purge_abandoned(&state, state.clock.now()).await {
                tracing::error!(error = %e, "abandoned upload purge failed");
            }
        }
    });
}
