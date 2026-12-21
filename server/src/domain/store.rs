use super::actor::Actor;
use super::reference::{round3, wilson};
use super::time;
use serde_json::{Value, json};
use sqlx::{Row, SqliteConnection};

pub const ELIGIBLE_USER: &str = "u.created_at <= ? AND (SELECT COUNT(*) FROM observations eo WHERE eo.author_id = u.id AND eo.deleted_at IS NULL) >= 3";

pub fn eligibility_cutoff() -> String {
    time::offset_now(chrono::Duration::days(-7))
}

pub async fn audit(
    conn: &mut SqliteConnection,
    viewer: &Actor,
    entity_type: &str,
    entity_id: &str,
) -> Result<(), sqlx::Error> {
    let now = time::now();
    sqlx::query(
        "INSERT OR IGNORE INTO access_audit (actor_id, actor_pseudonym, entity_type, entity_id, day, first_at) VALUES (?, ?, ?, ?, ?, ?)",
    )
    .bind(&viewer.id)
    .bind(&viewer.pseudonym)
    .bind(entity_type)
    .bind(entity_id)
    .bind(&now[..10])
    .bind(&now)
    .execute(conn)
    .await?;
    Ok(())
}

pub fn photo_json(row: &sqlx::sqlite::SqliteRow) -> Value {
    let id: String = row.get("id");
    json!({
        "id": id,
        "observation_id": row.get::<Option<String>, _>("observation_id"),
        "nest_id": row.get::<Option<String>, _>("nest_id"),
        "author_id": row.get::<Option<String>, _>("author_id"),
        "width": row.get::<i64, _>("width"),
        "height": row.get::<i64, _>("height"),
        "bytes": row.get::<i64, _>("bytes"),
        "created_at": row.get::<String, _>("created_at"),
        "url_thumb": format!("/api/v1/photos/{id}?size=thumb"),
        "url_full": format!("/api/v1/photos/{id}?size=full"),
        "under_review": false,
    })
}

pub async fn photos_of(
    conn: &mut SqliteConnection,
    column: &str,
    id: &str,
) -> Result<Vec<Value>, sqlx::Error> {
    let rows = sqlx::query(sqlx::AssertSqlSafe(format!(
        "SELECT * FROM photos WHERE {column} = ? AND deleted_at IS NULL ORDER BY created_at, id"
    )))
    .bind(id)
    .fetch_all(conn)
    .await?;
    Ok(rows.iter().map(photo_json).collect())
}

pub fn video_json(
    row: &sqlx::sqlite::SqliteRow,
    viewer: &Actor,
    signer: &crate::media::sign::UrlSigner,
) -> Value {
    let id: String = row.get("id");
    let ready = row.get::<String, _>("status") == "ready";
    let signed = ready.then(|| signer.sign(&id, &viewer.id));
    json!({
        "id": id,
        "observation_id": row.get::<Option<String>, _>("observation_id"),
        "nest_id": row.get::<Option<String>, _>("nest_id"),
        "author_id": row.get::<Option<String>, _>("author_id"),
        "status": row.get::<String, _>("status"),
        "bytes": row.get::<i64, _>("bytes"),
        "received_bytes": row.get::<i64, _>("received_bytes"),
        "width": row.get::<Option<i64>, _>("width"),
        "height": row.get::<Option<i64>, _>("height"),
        "rotation": row.get::<Option<i64>, _>("rotation"),
        "duration_ms": row.get::<Option<i64>, _>("duration_ms"),
        "frame_rate": row.get::<Option<f64>, _>("frame_rate"),
        "codec": row.get::<Option<String>, _>("codec"),
        "poster_width": row.get::<i64, _>("poster_width"),
        "poster_height": row.get::<i64, _>("poster_height"),
        "created_at": row.get::<String, _>("created_at"),
        "ready_at": row.get::<Option<String>, _>("ready_at"),
        "url_poster_thumb": format!("/api/v1/videos/{id}/poster?size=thumb"),
        "url_poster": format!("/api/v1/videos/{id}/poster?size=full"),
        "content_url": signed.as_ref().map(|s| s.path.clone()),
        "content_url_expires_at": signed.map(|s| s.expires_at),
        "under_review": false,
    })
}

pub async fn videos_of(
    conn: &mut SqliteConnection,
    column: &str,
    id: &str,
    viewer: &Actor,
    signer: &crate::media::sign::UrlSigner,
) -> Result<Vec<Value>, sqlx::Error> {
    let rows = sqlx::query(sqlx::AssertSqlSafe(format!(
        "SELECT * FROM videos WHERE {column} = ? AND deleted_at IS NULL AND (status = 'ready' OR author_id = ?) ORDER BY created_at, id"
    )))
    .bind(id)
    .bind(&viewer.id)
    .fetch_all(conn)
    .await?;
    Ok(rows.iter().map(|r| video_json(r, viewer, signer)).collect())
}

pub async fn counted_votes(
    conn: &mut SqliteConnection,
    observation_id: &str,
) -> Result<(i64, i64), sqlx::Error> {
    let sql = format!(
        "SELECT COALESCE(SUM(CASE WHEN v.value = 1 THEN 1 ELSE 0 END), 0) AS up,
                COALESCE(SUM(CASE WHEN v.value = -1 THEN 1 ELSE 0 END), 0) AS down
         FROM votes v JOIN users u ON u.id = v.voter_id
         WHERE v.observation_id = ? AND {ELIGIBLE_USER}"
    );
    let row = sqlx::query(sqlx::AssertSqlSafe(sql))
        .bind(observation_id)
        .bind(eligibility_cutoff())
        .fetch_one(conn)
        .await?;
    Ok((row.get("up"), row.get("down")))
}

pub async fn my_vote(
    conn: &mut SqliteConnection,
    observation_id: &str,
    user_id: &str,
) -> Result<Option<i64>, sqlx::Error> {
    sqlx::query_scalar("SELECT value FROM votes WHERE observation_id = ? AND voter_id = ?")
        .bind(observation_id)
        .bind(user_id)
        .fetch_optional(conn)
        .await
}

pub async fn is_eligible(conn: &mut SqliteConnection, user_id: &str) -> Result<bool, sqlx::Error> {
    let sql = format!("SELECT COUNT(*) FROM users u WHERE u.id = ? AND {ELIGIBLE_USER}");
    let n: i64 = sqlx::query_scalar(sqlx::AssertSqlSafe(sql))
        .bind(user_id)
        .bind(eligibility_cutoff())
        .fetch_one(conn)
        .await?;
    Ok(n > 0)
}

pub async fn vote_summary(
    conn: &mut SqliteConnection,
    observation_id: &str,
    viewer: &Actor,
) -> Result<Value, sqlx::Error> {
    let (up, down) = counted_votes(conn, observation_id).await?;
    let mine = my_vote(conn, observation_id, &viewer.id).await?;
    let counted = is_eligible(conn, &viewer.id).await?;
    Ok(json!({
        "observation_id": observation_id,
        "votes_up": up,
        "votes_down": down,
        "score": round3(wilson(up, down)),
        "my_vote": mine,
        "counted": counted,
    }))
}
