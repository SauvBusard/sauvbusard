use super::admin_users::{dead_condition, dead_cutoff};
use super::util::*;
use crate::app::{AppState, BackupState};
use crate::auth::accounts::{admin_event, retry_in};
use crate::auth::extract::AuthUser;
use crate::config::PhotoStoreKind;
use crate::domain::time;
use crate::error::{ApiError, ApiResult};
use axum::Json;
use axum::extract::{Query, State};
use chrono::{DateTime, Utc};
use serde_json::{Value, json};
use sqlx::{Row, SqliteConnection};
use std::time::{Duration, Instant};

const BACKUP_CACHE: Duration = Duration::from_secs(60);
const BACKUP_TIMEOUT: Duration = Duration::from_secs(2);
const STORE_PROBE_TIMEOUT: Duration = Duration::from_secs(5);
const SYNC_METRIC: &str = "litestream_sync_count";
const SYNC_ERROR_METRIC: &str = "litestream_sync_error_count";

pub async fn database_bytes(conn: &mut SqliteConnection) -> Result<i64, sqlx::Error> {
    sqlx::query_scalar("SELECT page_count * page_size FROM pragma_page_count(), pragma_page_size()")
        .fetch_one(conn)
        .await
}

fn cap(bytes: u64) -> Value {
    if bytes == 0 {
        Value::Null
    } else {
        json!(bytes)
    }
}

const PHOTO_IN_TRASH: &str =
    "(p.deleted_at IS NOT NULL OR o.deleted_at IS NOT NULL OR n.deleted_at IS NOT NULL)";

pub async fn summary(
    State(state): State<AppState>,
    AuthUser(actor): AuthUser,
) -> ApiResult<Json<Value>> {
    actor.require_admin_session()?;
    let mut conn = state.pool.acquire().await?;
    let mut by_status = json!({ "pending": 0, "active": 0, "rejected": 0, "suspended": 0 });
    for r in sqlx::query("SELECT status, COUNT(*) AS n FROM users GROUP BY status")
        .fetch_all(&mut *conn)
        .await?
    {
        by_status[r.get::<String, _>("status")] = json!(r.get::<i64, _>("n"));
    }
    let open_reports: i64 = sqlx::query_scalar(
        "SELECT COUNT(*) FROM (SELECT DISTINCT target_type, target_id FROM reports WHERE status = 'open')",
    )
    .fetch_one(&mut *conn)
    .await?;
    let deletion_pending: i64 =
        sqlx::query_scalar("SELECT COUNT(*) FROM users WHERE deletion_due_at IS NOT NULL")
            .fetch_one(&mut *conn)
            .await?;
    let mut dead = serde_json::Map::new();
    for kind in ["inactive", "pending_stale", "never_synced"] {
        let sql = format!(
            "SELECT COUNT(*) FROM users WHERE {} ?",
            dead_condition(kind).unwrap_or("1 = 1 AND 1 =")
        );
        let n: i64 = sqlx::query_scalar(sqlx::AssertSqlSafe(sql))
            .bind(dead_cutoff(kind, state.clock.now()))
            .fetch_one(&mut *conn)
            .await?;
        dead.insert(kind.into(), json!(n));
    }
    let oldest_pending_at: Option<String> =
        sqlx::query_scalar("SELECT MIN(created_at) FROM users WHERE status = 'pending'")
            .fetch_one(&mut *conn)
            .await?;
    let cards_to_review: i64 = sqlx::query_scalar(
        "SELECT COUNT(*) FROM users WHERE status = 'active' AND membership_card_state = 'submitted'",
    )
    .fetch_one(&mut *conn)
    .await?;
    let media_bytes: i64 = sqlx::query_scalar(
        "SELECT (SELECT COALESCE(SUM(bytes), 0) FROM photos) + (SELECT COALESCE(SUM(bytes + poster_bytes), 0) FROM videos)",
    )
    .fetch_one(&mut *conn)
    .await?;
    Ok(Json(json!({
        "users_by_status": by_status,
        "pending_count": by_status["pending"],
        "oldest_pending_at": oldest_pending_at,
        "open_reports": open_reports,
        "deletion_pending_count": deletion_pending,
        "dead_counts": dead,
        "trash_items": crate::trash::count(&mut conn).await?,
        "media_bytes": media_bytes,
        "membership_cards_to_review": cards_to_review,
        "media_cap_bytes": cap(state.config.media_storage_max_bytes),
        "database_bytes": database_bytes(&mut conn).await?,
    })))
}

fn wal_bytes(database_url: &str) -> u64 {
    let path = database_url
        .strip_prefix("sqlite://")
        .or_else(|| database_url.strip_prefix("sqlite:"))
        .and_then(|p| p.split('?').next())
        .unwrap_or("");
    std::fs::metadata(format!("{path}-wal")).map_or(0, |m| m.len())
}

pub async fn storage(
    State(state): State<AppState>,
    AuthUser(actor): AuthUser,
    Query(p): Query<Params>,
) -> ApiResult<Json<Value>> {
    actor.require_admin_session()?;
    let lim = limit(&p, 100, 500)?;
    let cursor = pair_cursor(&p)?;
    let mut conn = state.pool.acquire().await?;
    let totals = sqlx::query(
        "SELECT (SELECT COALESCE(SUM(bytes), 0) FROM photos) AS photos_bytes,
                (SELECT COALESCE(SUM(bytes), 0) FROM videos WHERE status = 'ready') AS videos_bytes,
                (SELECT COALESCE(SUM(poster_bytes), 0) FROM videos) AS posters_bytes,
                (SELECT COALESCE(SUM(received_bytes), 0) FROM videos WHERE status = 'uploading') AS uploading_bytes,
                (SELECT COALESCE(SUM(membership_card_bytes), 0) FROM users) AS membership_cards_bytes",
    )
    .fetch_one(&mut *conn)
    .await?;
    let photo_trash: i64 = sqlx::query_scalar(sqlx::AssertSqlSafe(format!(
        "SELECT COALESCE(SUM(p.bytes), 0) FROM photos p LEFT JOIN observations o ON o.id = p.observation_id LEFT JOIN nests n ON n.id = p.nest_id WHERE {PHOTO_IN_TRASH}"
    )))
    .fetch_one(&mut *conn)
    .await?;
    let video_trash: i64 = sqlx::query_scalar(sqlx::AssertSqlSafe(format!(
        "SELECT COALESCE(SUM(p.bytes + p.poster_bytes), 0) FROM videos p LEFT JOIN observations o ON o.id = p.observation_id LEFT JOIN nests n ON n.id = p.nest_id WHERE {PHOTO_IN_TRASH}"
    )))
    .fetch_one(&mut *conn)
    .await?;
    let mut qb = sqlx::QueryBuilder::<sqlx::Sqlite>::new(format!(
        "SELECT * FROM (SELECT u.id AS user_id, u.pseudonym,
           (SELECT COALESCE(SUM(p.bytes), 0) FROM photos p WHERE p.author_id = u.id) AS photos_bytes,
           (SELECT COALESCE(SUM(p.bytes + p.poster_bytes), 0) FROM videos p WHERE p.author_id = u.id) AS videos_bytes,
           (SELECT COALESCE(SUM(p.bytes), 0) FROM photos p LEFT JOIN observations o ON o.id = p.observation_id LEFT JOIN nests n ON n.id = p.nest_id WHERE p.author_id = u.id AND {PHOTO_IN_TRASH})
           + (SELECT COALESCE(SUM(p.bytes + p.poster_bytes), 0) FROM videos p LEFT JOIN observations o ON o.id = p.observation_id LEFT JOIN nests n ON n.id = p.nest_id WHERE p.author_id = u.id AND {PHOTO_IN_TRASH}) AS trash_bytes
         FROM users u) t WHERE photos_bytes + videos_bytes > 0"
    ));
    if let Some((total, id)) = &cursor {
        let total: i64 = total
            .parse()
            .map_err(|_| ApiError::invalid("cursor", "invalid cursor"))?;
        qb.push(" AND (photos_bytes + videos_bytes, user_id) < (")
            .push_bind(total)
            .push(", ")
            .push_bind(id.clone())
            .push(")");
    }
    qb.push(" ORDER BY photos_bytes + videos_bytes DESC, user_id DESC LIMIT ")
        .push_bind(lim + 1);
    let rows = qb.build().fetch_all(&mut *conn).await?;
    let more = rows.len() as i64 > lim;
    let mut users = Vec::new();
    let mut last = None;
    for r in rows.iter().take(lim as usize) {
        let (photos, videos): (i64, i64) = (r.get("photos_bytes"), r.get("videos_bytes"));
        users.push(json!({
            "user_id": r.get::<String, _>("user_id"),
            "pseudonym": r.get::<String, _>("pseudonym"),
            "photos_bytes": photos,
            "videos_bytes": videos,
            "trash_bytes": r.get::<i64, _>("trash_bytes"),
        }));
        last = Some(((photos + videos).to_string(), r.get::<String, _>("user_id")));
    }
    let next = if more { last } else { None };
    Ok(Json(json!({
        "photos_bytes": totals.get::<i64, _>("photos_bytes"),
        "videos_bytes": totals.get::<i64, _>("videos_bytes"),
        "posters_bytes": totals.get::<i64, _>("posters_bytes"),
        "membership_cards_bytes": totals.get::<i64, _>("membership_cards_bytes"),
        "trash_bytes": photo_trash + video_trash,
        "uploads_in_progress_bytes": totals.get::<i64, _>("uploading_bytes"),
        "media_cap_bytes": cap(state.config.media_storage_max_bytes),
        "database_bytes": database_bytes(&mut conn).await?,
        "wal_bytes": wal_bytes(&state.config.database_url),
        "video_quota_bytes_per_user": state.config.video_quota_bytes_per_user,
        "users": users,
        "next_cursor": next.map(|(a, b)| encode_cursor(&[&a, &b])),
    })))
}

async fn store_probe(state: &AppState) -> bool {
    let key = format!("probe/{}", uuid::Uuid::now_v7());
    let payload = bytes::Bytes::from_static(b"sauvbusard-probe");
    let run = async {
        state.photos.put(&key, payload.clone()).await?;
        let read = state.photos.get(&key).await?;
        state.photos.delete(&key).await?;
        Ok::<bool, String>(read.as_deref() == Some(payload.as_ref()))
    };
    matches!(
        tokio::time::timeout(STORE_PROBE_TIMEOUT, run).await,
        Ok(Ok(true))
    )
}

async fn fetch_metrics(url: &str) -> Option<String> {
    use tokio::io::{AsyncReadExt, AsyncWriteExt};
    let rest = url.strip_prefix("http://")?;
    let (authority, path) = rest.split_once('/').map_or((rest, ""), |(a, p)| (a, p));
    let address = if authority.contains(':') {
        authority.to_string()
    } else {
        format!("{authority}:80")
    };
    let run = async {
        let mut stream = tokio::net::TcpStream::connect(&address).await.ok()?;
        let request =
            format!("GET /{path} HTTP/1.0\r\nHost: {authority}\r\nConnection: close\r\n\r\n");
        stream.write_all(request.as_bytes()).await.ok()?;
        let mut buf = Vec::new();
        stream
            .take(2 * 1024 * 1024)
            .read_to_end(&mut buf)
            .await
            .ok()?;
        let text = String::from_utf8_lossy(&buf).into_owned();
        text.starts_with("HTTP/1.")
            .then(|| text.split_once("\r\n\r\n").map(|(_, b)| b.to_string()))
            .flatten()
    };
    tokio::time::timeout(BACKUP_TIMEOUT, run)
        .await
        .ok()
        .flatten()
}

fn metric_sum(body: &str, name: &str) -> Option<f64> {
    body.lines()
        .filter(|l| !l.starts_with('#'))
        .filter(|l| {
            l.strip_prefix(name)
                .is_some_and(|r| r.starts_with('{') || r.starts_with(' '))
        })
        .filter_map(|l| l.rsplit(' ').next()?.parse::<f64>().ok())
        .reduce(|a, b| a + b)
}

pub fn parse_replication(body: &str) -> Option<(f64, f64)> {
    let syncs = metric_sum(body, SYNC_METRIC)?;
    Some((syncs, metric_sum(body, SYNC_ERROR_METRIC).unwrap_or(0.0)))
}

pub fn advance_replication(state: &mut BackupState, sample: (f64, f64), now: DateTime<Utc>) {
    let healthy = match state.sample.filter(|prev| sample.0 >= prev.0) {
        Some(prev) => sample.0 > prev.0 && sample.1 <= prev.1,
        None => sample.0 > 0.0 && sample.1 == 0.0,
    };
    if healthy {
        state.last_ok = Some(now);
    }
    state.sample = Some(sample);
}

async fn backup(state: &AppState) -> Value {
    let Some(url) = state.config.litestream_metrics_url.as_deref() else {
        return json!({ "source": "unknown", "last_replicated_at": null });
    };
    let fresh = state
        .backup_cache
        .lock()
        .ok()
        .and_then(|c| c.fetched_at)
        .is_some_and(|at| at.elapsed() < BACKUP_CACHE);
    if !fresh {
        let sample = fetch_metrics(url).await.and_then(|b| parse_replication(&b));
        if let Ok(mut c) = state.backup_cache.lock() {
            c.fetched_at = Some(Instant::now());
            match sample {
                Some(sample) => advance_replication(&mut c, sample, state.clock.now()),
                None => c.sample = None,
            }
        }
    }
    let last = state.backup_cache.lock().ok().and_then(|c| c.last_ok);
    match last {
        Some(t) => json!({ "source": "litestream_metrics", "last_replicated_at": time::fmt(t) }),
        None => json!({ "source": "unknown", "last_replicated_at": null }),
    }
}

async fn last_snapshot(state: &AppState) -> Option<String> {
    let raw = tokio::fs::read(state.config.snapshot_dir.join("manifest.json"))
        .await
        .ok()?;
    let manifest: Value = serde_json::from_slice(&raw).ok()?;
    let at = manifest.get("generated_at")?.as_str()?;
    time::normalize(at)
}

pub async fn health(
    State(state): State<AppState>,
    AuthUser(actor): AuthUser,
) -> ApiResult<Json<Value>> {
    actor.require_admin_session()?;
    let database_ok = sqlx::query_scalar::<_, i64>("SELECT 1")
        .fetch_one(&state.pool)
        .await
        .is_ok();
    let last_purge: Option<String> =
        sqlx::query_scalar("SELECT value FROM server_state WHERE key = 'last_purge_at'")
            .fetch_optional(&state.pool)
            .await?;
    Ok(Json(json!({
        "version": format!("{}+{}", env!("CARGO_PKG_VERSION"), env!("SAUVBUSARD_GIT_SHA")),
        "started_at": time::fmt(state.started_at),
        "database_ok": database_ok,
        "store_ok": store_probe(&state).await,
        "store_kind": match state.config.photo_store {
            PhotoStoreKind::Fs => "fs",
            PhotoStoreKind::S3 => "s3",
        },
        "last_purge_at": last_purge,
        "last_snapshot_at": last_snapshot(&state).await,
        "backup": backup(&state).await,
    })))
}

pub async fn events(
    State(state): State<AppState>,
    AuthUser(actor): AuthUser,
    Query(p): Query<Params>,
) -> ApiResult<Json<Value>> {
    actor.require_admin_session()?;
    let lim = limit(&p, 100, 500)?;
    let mut qb = sqlx::QueryBuilder::<sqlx::Sqlite>::new(
        "SELECT id, actor_id, actor_pseudonym, action, target_type, target_id, detail, at FROM admin_events WHERE 1 = 1",
    );
    if let Some(v) = time_bound(&p, "from", false)? {
        qb.push(" AND at >= ").push_bind(v);
    }
    if let Some(v) = time_bound(&p, "to", true)? {
        qb.push(" AND at < ").push_bind(v);
    }
    if let Some(v) = p.get("actor_id") {
        qb.push(" AND actor_id = ").push_bind(v.clone());
    }
    if let Some(v) = p.get("target_id") {
        qb.push(" AND target_id = ").push_bind(v.clone());
    }
    if let Some((at, id)) = pair_cursor(&p)? {
        qb.push(" AND (at, id) < (")
            .push_bind(at)
            .push(", ")
            .push_bind(id)
            .push(")");
    }
    qb.push(" ORDER BY at DESC, id DESC LIMIT ")
        .push_bind(lim + 1);
    let rows = qb.build().fetch_all(&state.pool).await?;
    let more = rows.len() as i64 > lim;
    let mut items = Vec::new();
    let mut last = None;
    for r in rows.iter().take(lim as usize) {
        let (at, id): (String, String) = (r.get("at"), r.get("id"));
        items.push(json!({
            "id": id,
            "actor_id": r.get::<String, _>("actor_id"),
            "actor_pseudonym": r.get::<String, _>("actor_pseudonym"),
            "action": r.get::<String, _>("action"),
            "target_type": r.get::<String, _>("target_type"),
            "target_id": r.get::<String, _>("target_id"),
            "detail": serde_json::from_str::<Value>(&r.get::<String, _>("detail")).unwrap_or(Value::Null),
            "at": at,
        }));
        last = Some((at, id));
    }
    Ok(Json(page(items, if more { last } else { None })))
}

const REFRESH_EVERY_MIN: i64 = 10;
const REFRESH_ACTION: &str = "snapshot_refreshed";

pub async fn refresh_snapshot(
    State(state): State<AppState>,
    AuthUser(actor): AuthUser,
) -> ApiResult<Json<Value>> {
    actor.require_admin_session()?;
    crate::exports::salt(&state)?;
    let now = state.clock.now();
    let at = time::fmt(now);
    let mut tx = state.pool.begin_with("BEGIN IMMEDIATE").await?;
    let last: Option<String> =
        sqlx::query_scalar("SELECT MAX(at) FROM admin_events WHERE action = ?")
            .bind(REFRESH_ACTION)
            .fetch_one(&mut *tx)
            .await?;
    if let Some(wait) = last.and_then(|l| time::parse(&l)).and_then(|l| {
        retry_in(
            &time::fmt(l + chrono::Duration::minutes(REFRESH_EVERY_MIN)),
            now,
        )
    }) {
        return Err(ApiError::rate_limited(wait));
    }
    admin_event(
        &mut tx,
        (&actor.id, &actor.pseudonym),
        REFRESH_ACTION,
        ("snapshot", "manifest"),
        &json!({}),
        &at,
    )
    .await?;
    tx.commit().await?;
    match crate::snapshot::generate(&state.pool, &state.config, &state.config.snapshot_dir).await {
        Ok(manifest) => Ok(Json(manifest)),
        Err(e) => {
            sqlx::query("DELETE FROM admin_events WHERE action = ? AND at = ?")
                .bind(REFRESH_ACTION)
                .bind(&at)
                .execute(&state.pool)
                .await?;
            Err(ApiError::internal(e))
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    const BODY: &str = "# HELP x\nlitestream_sync_count{db=\"/data/busard.db\"} 11\nlitestream_sync_error_count{db=\"/data/busard.db\"} 0\nlitestream_sync_count_other 5\n";

    #[test]
    fn litestream_counters_are_parsed_by_exact_name() {
        assert_eq!(parse_replication(BODY), Some((11.0, 0.0)));
        assert_eq!(parse_replication("litestream_db_size 1\n"), None);
    }

    #[test]
    fn replication_is_ok_only_while_syncs_advance_without_new_errors() {
        let t = |s| DateTime::from_timestamp(s, 0).unwrap();
        let mut st = BackupState::default();
        advance_replication(&mut st, (5.0, 0.0), t(100));
        assert_eq!(st.last_ok, Some(t(100)));
        advance_replication(&mut st, (5.0, 0.0), t(200));
        assert_eq!(st.last_ok, Some(t(100)));
        advance_replication(&mut st, (9.0, 1.0), t(300));
        assert_eq!(st.last_ok, Some(t(100)));
        advance_replication(&mut st, (12.0, 1.0), t(400));
        assert_eq!(st.last_ok, Some(t(400)));
        advance_replication(&mut st, (2.0, 0.0), t(500));
        assert_eq!(st.last_ok, Some(t(500)));
        let mut st = BackupState::default();
        advance_replication(&mut st, (5.0, 2.0), t(100));
        assert_eq!(st.last_ok, None);
    }
}
