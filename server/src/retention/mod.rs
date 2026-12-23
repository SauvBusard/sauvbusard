use crate::app::AppState;
use crate::auth::accounts::{erase_user, remove_card};
use crate::domain::time;
use crate::photos::{FEEDBACK_MEDIA_PREFIX, MEMBERSHIP_CARD_PREFIX, PhotoStore};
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
const ORPHAN_CARD_GRACE_HOURS: i64 = 1;

#[derive(Debug, Default, PartialEq, Eq)]
pub struct Report {
    pub accounts: u64,
    pub observations: u64,
    pub nests: u64,
    pub visits: u64,
    pub chicks: u64,
    pub field_days: u64,
    pub photos: u64,
    pub videos: u64,
    pub refresh_tokens: u64,
    pub personal_tokens: u64,
    pub audit: u64,
    pub pending_accounts: u64,
    pub rejected_accounts: u64,
    pub due_deletions: u64,
    pub reset_codes: u64,
    pub account_events: u64,
    pub admin_events: u64,
    pub reports: u64,
    pub membership_cards: u64,
    pub orphan_membership_cards: u64,
    pub feedback_reports: u64,
    pub feedback_media: u64,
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
    for table in [
        "observations",
        "nests",
        "nest_visits",
        "nest_chicks",
        "field_days",
    ] {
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
    report.field_days = delete_soft("field_days")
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

    let inactive = before(INACTIVE_ACCOUNT_DAYS);
    sqlx::query(
        "UPDATE field_days SET notes = '', updated_by = NULL
         WHERE author_id IN (SELECT id FROM users WHERE last_seen_at < ?)",
    )
    .bind(&inactive)
    .execute(&mut *tx)
    .await
    .map_err(e)?;
    crate::history::forget_field_day_notes(&mut tx, &inactive)
        .await
        .map_err(e)?;
    sqlx::query(
        "UPDATE field_days SET updated_by = NULL
         WHERE updated_by IN (SELECT id FROM users WHERE last_seen_at < ?)",
    )
    .bind(&inactive)
    .execute(&mut *tx)
    .await
    .map_err(e)?;

    let mut cards: Vec<String> = Vec::new();
    cards.extend(
        card_keys(&mut tx, "last_seen_at < ?", &before(INACTIVE_ACCOUNT_DAYS))
            .await
            .map_err(e)?,
    );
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
    report.personal_tokens = sqlx::query(
        "DELETE FROM personal_tokens WHERE expires_at < ?1 OR (revoked_at IS NOT NULL AND revoked_at < ?1)",
    )
    .bind(&tokens)
    .execute(&mut *tx)
    .await
    .map_err(e)?
    .rows_affected();

    let pending = "status = 'pending' AND COALESCE(membership_card_requested_at, created_at) < ?";
    cards.extend(
        card_keys(&mut tx, pending, &before(PENDING_ACCOUNT_DAYS))
            .await
            .map_err(e)?,
    );
    report.pending_accounts = sqlx::query(sqlx::AssertSqlSafe(format!(
        "DELETE FROM users WHERE {pending}"
    )))
    .bind(before(PENDING_ACCOUNT_DAYS))
    .execute(&mut *tx)
    .await
    .map_err(e)?
    .rows_affected();
    let rejected = "status = 'rejected' AND status_changed_at < ?";
    cards.extend(
        card_keys(&mut tx, rejected, &before(REJECTED_ACCOUNT_DAYS))
            .await
            .map_err(e)?,
    );
    report.rejected_accounts = sqlx::query(sqlx::AssertSqlSafe(format!(
        "DELETE FROM users WHERE {rejected}"
    )))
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
    report.feedback_reports = sqlx::query("DELETE FROM feedback_reports WHERE created_at < ?")
        .bind(before(crate::feedback::RETENTION_DAYS))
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

    report.membership_cards = cards.len() as u64;
    for key in &cards {
        remove_card(photos, key).await;
    }
    for (id, mode) in due {
        erase_user(pool, photos, &id, &mode).await.map_err(e)?;
        report.due_deletions += 1;
    }
    remove_files(photos, &files).await;
    report.orphan_membership_cards = sweep_orphan_cards(pool, photos, now).await?;
    report.feedback_media = sweep_feedback_media(pool, photos, now).await?;
    tracing::info!(?report, "retention purge done");
    Ok(report)
}

async fn card_keys(
    tx: &mut sqlx::SqliteConnection,
    condition: &str,
    bound: &str,
) -> Result<Vec<String>, sqlx::Error> {
    sqlx::query_scalar(sqlx::AssertSqlSafe(format!(
        "SELECT membership_card_key FROM users WHERE membership_card_key IS NOT NULL AND {condition}"
    )))
    .bind(bound)
    .fetch_all(tx)
    .await
}

async fn sweep_orphan_cards(
    pool: &SqlitePool,
    photos: &dyn PhotoStore,
    now: DateTime<Utc>,
) -> Result<u64, String> {
    let objects = photos.list(MEMBERSHIP_CARD_PREFIX).await?;
    let referenced: std::collections::HashSet<String> = sqlx::query_scalar(
        "SELECT membership_card_key FROM users WHERE membership_card_key IS NOT NULL",
    )
    .fetch_all(pool)
    .await
    .map_err(|x| x.to_string())?
    .into_iter()
    .collect();
    let cutoff = now - Duration::hours(ORPHAN_CARD_GRACE_HOURS);
    let mut swept = 0;
    for object in objects {
        if object.last_modified < cutoff && !referenced.contains(&object.key) {
            remove_card(photos, &object.key).await;
            swept += 1;
        }
    }
    Ok(swept)
}

async fn sweep_feedback_media(
    pool: &SqlitePool,
    photos: &dyn PhotoStore,
    now: DateTime<Utc>,
) -> Result<u64, String> {
    let e = |x: sqlx::Error| x.to_string();
    let expired: Vec<(String, String)> = sqlx::query_as(
        "SELECT id, storage_key FROM feedback_media WHERE status = 'pending' AND storage_key IS NOT NULL AND created_at < ?",
    )
    .bind(time::fmt(now - Duration::days(crate::feedback::PENDING_MEDIA_DAYS)))
    .fetch_all(pool)
    .await
    .map_err(e)?;
    let mut swept = 0;
    for (id, key) in expired {
        photos.delete(&key).await?;
        sqlx::query(
            "UPDATE feedback_media SET status = 'expired', storage_key = NULL WHERE id = ?",
        )
        .bind(&id)
        .execute(pool)
        .await
        .map_err(e)?;
        swept += 1;
    }
    let referenced: std::collections::HashSet<String> =
        sqlx::query_scalar("SELECT storage_key FROM feedback_media WHERE storage_key IS NOT NULL")
            .fetch_all(pool)
            .await
            .map_err(e)?
            .into_iter()
            .collect();
    let cutoff = now - Duration::hours(ORPHAN_CARD_GRACE_HOURS);
    for object in photos.list(FEEDBACK_MEDIA_PREFIX).await? {
        if object.last_modified < cutoff && !referenced.contains(&object.key) {
            photos.delete(&object.key).await?;
            swept += 1;
        }
    }
    Ok(swept)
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
