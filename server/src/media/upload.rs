use crate::app::AppState;
use crate::domain::time;
use crate::media::{poster_key, poster_thumb_key, video_key};
use chrono::{DateTime, Duration, Utc};
use sqlx::Row;
use std::path::PathBuf;

pub fn part_path(state: &AppState, id: &str) -> PathBuf {
    state.config.media_upload_dir.join(format!("{id}.part"))
}

pub async fn erase_files(state: &AppState, id: &str) {
    let _ = tokio::fs::remove_file(part_path(state, id)).await;
    for key in [video_key(id), poster_key(id), poster_thumb_key(id)] {
        let _ = state.photos.delete(&key).await;
    }
}

pub async fn erase_upload(state: &AppState, id: &str) -> Result<(), sqlx::Error> {
    sqlx::query("DELETE FROM videos WHERE id = ? AND status = 'uploading'")
        .bind(id)
        .execute(&state.pool)
        .await?;
    erase_files(state, id).await;
    Ok(())
}

pub async fn purge_abandoned(state: &AppState, now: DateTime<Utc>) -> Result<u64, sqlx::Error> {
    let cutoff = time::fmt(now - Duration::hours(state.config.media_upload_ttl_h as i64));
    let stale: Vec<String> =
        sqlx::query_scalar("SELECT id FROM videos WHERE status = 'uploading' AND updated_at < ?")
            .bind(&cutoff)
            .fetch_all(&state.pool)
            .await?;
    for id in &stale {
        erase_upload(state, id).await?;
    }
    let live: Vec<String> = sqlx::query("SELECT id FROM videos WHERE status = 'uploading'")
        .fetch_all(&state.pool)
        .await?
        .iter()
        .map(|r| r.get("id"))
        .collect();
    if let Ok(mut dir) = tokio::fs::read_dir(&state.config.media_upload_dir).await {
        while let Ok(Some(entry)) = dir.next_entry().await {
            let name = entry.file_name().to_string_lossy().to_string();
            if let Some(id) = name.strip_suffix(".part")
                && !live.iter().any(|l| l == id)
            {
                let _ = tokio::fs::remove_file(entry.path()).await;
            }
        }
    }
    Ok(stale.len() as u64)
}
