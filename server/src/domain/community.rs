use super::actor::Actor;
use super::reference::reputation;
use super::store::{ELIGIBLE_USER, eligibility_cutoff};
use serde_json::{Value, json};
use sqlx::{Row, SqliteConnection};

pub async fn public_user(
    conn: &mut SqliteConnection,
    id: &str,
    viewer: &Actor,
) -> Result<Option<Value>, sqlx::Error> {
    let Some(u) =
        sqlx::query("SELECT id, pseudonym, display_name, role, created_at FROM users WHERE id = ? AND deletion_due_at IS NULL AND (status = 'active' OR ?)")
            .bind(id)
            .bind(viewer.is_admin())
            .fetch_optional(&mut *conn)
            .await?
    else {
        return Ok(None);
    };
    if crate::moderation::is_blocked(conn, &viewer.id, Some(id)).await? {
        let (score, level) = reputation(0, 0, 0);
        let created: String = u.get("created_at");
        return Ok(Some(json!({
            "id": u.get::<String, _>("id"),
            "pseudonym": crate::moderation::HIDDEN_PSEUDONYM,
            "display_name": Value::Null,
            "role": u.get::<String, _>("role"),
            "member_since": &created[..7],
            "observation_count": 0,
            "nest_count": 0,
            "votes_up_received": 0,
            "votes_down_received": 0,
            "endorsement_count": 0,
            "reputation": score,
            "reputation_level": level,
            "endorsed_by_me": false,
            "blocked_by_me": true,
        })));
    }
    let obs: i64 = sqlx::query_scalar(
        "SELECT COUNT(*) FROM observations WHERE author_id = ? AND deleted_at IS NULL",
    )
    .bind(id)
    .fetch_one(&mut *conn)
    .await?;
    let nests: i64 =
        sqlx::query_scalar("SELECT COUNT(*) FROM nests WHERE author_id = ? AND deleted_at IS NULL")
            .bind(id)
            .fetch_one(&mut *conn)
            .await?;
    let votes_sql = format!(
        "SELECT COALESCE(SUM(CASE WHEN v.value = 1 THEN 1 ELSE 0 END), 0) AS up,
                COALESCE(SUM(CASE WHEN v.value = -1 THEN 1 ELSE 0 END), 0) AS down
         FROM votes v JOIN observations o ON o.id = v.observation_id JOIN users u ON u.id = v.voter_id
         WHERE o.author_id = ? AND o.deleted_at IS NULL AND {ELIGIBLE_USER}"
    );
    let v = sqlx::query(sqlx::AssertSqlSafe(votes_sql))
        .bind(id)
        .bind(eligibility_cutoff())
        .fetch_one(&mut *conn)
        .await?;
    let (up, down): (i64, i64) = (v.get("up"), v.get("down"));
    let end_sql = format!(
        "SELECT COUNT(*) FROM endorsements e JOIN users u ON u.id = e.endorser_id WHERE e.user_id = ? AND {ELIGIBLE_USER}"
    );
    let endorsements: i64 = sqlx::query_scalar(sqlx::AssertSqlSafe(end_sql))
        .bind(id)
        .bind(eligibility_cutoff())
        .fetch_one(&mut *conn)
        .await?;
    let mine: i64 = sqlx::query_scalar(
        "SELECT COUNT(*) FROM endorsements WHERE user_id = ? AND endorser_id = ?",
    )
    .bind(id)
    .bind(&viewer.id)
    .fetch_one(&mut *conn)
    .await?;
    let (score, level) = reputation(up, down, endorsements);
    let created: String = u.get("created_at");
    Ok(Some(json!({
        "id": u.get::<String, _>("id"),
        "pseudonym": u.get::<String, _>("pseudonym"),
        "display_name": u.get::<Option<String>, _>("display_name"),
        "role": u.get::<String, _>("role"),
        "member_since": &created[..7],
        "observation_count": obs,
        "nest_count": nests,
        "votes_up_received": up,
        "votes_down_received": down,
        "endorsement_count": endorsements,
        "reputation": score,
        "reputation_level": level,
        "endorsed_by_me": mine > 0,
        "blocked_by_me": false,
    })))
}
