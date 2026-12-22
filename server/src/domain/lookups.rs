use super::actor::Actor;
use super::store::{self, ELIGIBLE_USER, eligibility_cutoff};
use super::time;
use crate::media::sign::UrlSigner;
use crate::moderation::{REVIEW_THRESHOLD, Target};
use serde_json::Value;
use sqlx::{Row, SqliteConnection};
use std::collections::{HashMap, HashSet};
use std::sync::Mutex;

#[derive(Clone, Copy, PartialEq, Eq)]
pub enum Parent {
    Observation,
    Nest,
}

impl Parent {
    fn column(self) -> &'static str {
        match self {
            Parent::Observation => "observation_id",
            Parent::Nest => "nest_id",
        }
    }
}

pub struct Lookups {
    blocked: HashSet<String>,
    reviewed: HashSet<(String, String)>,
    photos: HashMap<String, Vec<Value>>,
    videos: HashMap<String, Vec<Value>>,
    votes: HashMap<String, (i64, i64)>,
    my_votes: HashMap<String, i64>,
    audits: Mutex<Vec<(&'static str, String)>>,
}

fn json_ids(ids: &[String]) -> String {
    serde_json::to_string(ids).expect("serialize ids")
}

impl Lookups {
    pub async fn load(
        conn: &mut SqliteConnection,
        viewer: &Actor,
        signer: &UrlSigner,
        parent: Parent,
        ids: &[String],
    ) -> Result<Lookups, sqlx::Error> {
        let blocked: HashSet<String> = if viewer.id.is_empty() {
            HashSet::new()
        } else {
            sqlx::query_scalar("SELECT blocked_id FROM user_blocks WHERE blocker_id = ?")
                .bind(&viewer.id)
                .fetch_all(&mut *conn)
                .await?
                .into_iter()
                .collect()
        };
        let reviewed: HashSet<(String, String)> = sqlx::query_as(
            "SELECT r.target_type, r.target_id FROM reports r
             JOIN users u ON u.id = r.reporter_id AND u.status = 'active'
             WHERE r.status = 'open'
             GROUP BY r.target_type, r.target_id
             HAVING COUNT(DISTINCT r.reporter_id) >= ?",
        )
        .bind(REVIEW_THRESHOLD)
        .fetch_all(&mut *conn)
        .await?
        .into_iter()
        .collect();
        let mut lk = Lookups {
            blocked,
            reviewed,
            photos: HashMap::new(),
            videos: HashMap::new(),
            votes: HashMap::new(),
            my_votes: HashMap::new(),
            audits: Mutex::new(Vec::new()),
        };
        if ids.is_empty() {
            return Ok(lk);
        }
        let list = json_ids(ids);
        let col = parent.column();
        let rows = sqlx::query(sqlx::AssertSqlSafe(format!(
            "SELECT * FROM photos WHERE {col} IN (SELECT value FROM json_each(?)) AND deleted_at IS NULL ORDER BY created_at, id"
        )))
        .bind(&list)
        .fetch_all(&mut *conn)
        .await?;
        for r in &rows {
            let key: String = r.get(col);
            lk.photos.entry(key).or_default().push(store::photo_json(r));
        }
        let rows = sqlx::query(sqlx::AssertSqlSafe(format!(
            "SELECT * FROM videos WHERE {col} IN (SELECT value FROM json_each(?)) AND deleted_at IS NULL AND (status = 'ready' OR author_id = ?) ORDER BY created_at, id"
        )))
        .bind(&list)
        .bind(&viewer.id)
        .fetch_all(&mut *conn)
        .await?;
        for r in &rows {
            let key: String = r.get(col);
            lk.videos
                .entry(key)
                .or_default()
                .push(store::video_json(r, viewer, signer));
        }
        if parent == Parent::Observation {
            let sql = format!(
                "SELECT v.observation_id AS id,
                        COALESCE(SUM(CASE WHEN v.value = 1 THEN 1 ELSE 0 END), 0) AS up,
                        COALESCE(SUM(CASE WHEN v.value = -1 THEN 1 ELSE 0 END), 0) AS down
                 FROM votes v JOIN users u ON u.id = v.voter_id
                 WHERE v.observation_id IN (SELECT value FROM json_each(?)) AND {ELIGIBLE_USER}
                 GROUP BY v.observation_id"
            );
            for r in sqlx::query(sqlx::AssertSqlSafe(sql))
                .bind(&list)
                .bind(eligibility_cutoff())
                .fetch_all(&mut *conn)
                .await?
            {
                lk.votes.insert(r.get("id"), (r.get("up"), r.get("down")));
            }
            let mine: Vec<(String, i64)> = sqlx::query_as(
                "SELECT observation_id, value FROM votes WHERE voter_id = ? AND observation_id IN (SELECT value FROM json_each(?))",
            )
            .bind(&viewer.id)
            .bind(&list)
            .fetch_all(&mut *conn)
            .await?;
            lk.my_votes = mine.into_iter().collect();
        }
        Ok(lk)
    }

    pub fn is_blocked(&self, author: Option<&str>) -> bool {
        author.is_some_and(|a| self.blocked.contains(a))
    }

    pub fn under_review(&self, target: Target, id: &str) -> bool {
        target.can_be_hidden()
            && self
                .reviewed
                .contains(&(target.as_str().to_string(), id.to_string()))
    }

    pub fn photos(&self, id: &str) -> Vec<Value> {
        self.photos.get(id).cloned().unwrap_or_default()
    }

    pub fn videos(&self, id: &str) -> Vec<Value> {
        self.videos.get(id).cloned().unwrap_or_default()
    }

    pub fn votes(&self, id: &str) -> (i64, i64) {
        self.votes.get(id).copied().unwrap_or((0, 0))
    }

    pub fn my_vote(&self, id: &str) -> Option<i64> {
        self.my_votes.get(id).copied()
    }

    pub fn audit(&self, entity_type: &'static str, id: &str) {
        self.audits
            .lock()
            .unwrap_or_else(|e| e.into_inner())
            .push((entity_type, id.to_string()));
    }

    pub async fn flush(
        &self,
        conn: &mut SqliteConnection,
        viewer: &Actor,
    ) -> Result<(), sqlx::Error> {
        let pending = std::mem::take(&mut *self.audits.lock().unwrap_or_else(|e| e.into_inner()));
        if pending.is_empty() {
            return Ok(());
        }
        let now = time::now();
        for chunk in pending.chunks(500) {
            let mut qb = sqlx::QueryBuilder::<sqlx::Sqlite>::new(
                "INSERT OR IGNORE INTO access_audit (actor_id, actor_pseudonym, entity_type, entity_id, day, first_at) ",
            );
            qb.push_values(chunk, |mut b, (kind, id)| {
                b.push_bind(viewer.id.clone())
                    .push_bind(viewer.pseudonym.clone())
                    .push_bind(*kind)
                    .push_bind(id.clone())
                    .push_bind(now[..10].to_string())
                    .push_bind(now.clone());
            });
            qb.build().execute(&mut *conn).await?;
        }
        Ok(())
    }
}
