use crate::app::AppState;
use crate::auth::accounts::admin_event;
use crate::db;
use crate::domain::actor::{Actor, Role};
use crate::domain::reference::SPECIES;
use crate::domain::time;
use crate::error::{ApiError, ApiResult};
use crate::media::{poster_key, poster_thumb_key, video_key};
use crate::photos::{PhotoStore, full_key, thumb_key};
use chrono::Duration;
use serde_json::{Value, json};
use sqlx::{Row, SqliteConnection, SqlitePool};

pub const TRASH_DAYS: i64 = 90;

#[derive(Clone, Copy, PartialEq, Eq, Debug)]
pub enum Kind {
    Observation,
    Nest,
    Visit,
    Chick,
    Photo,
    Video,
    FieldDay,
}

impl Kind {
    pub const ALL: [Kind; 7] = [
        Kind::Observation,
        Kind::Nest,
        Kind::Visit,
        Kind::Chick,
        Kind::Photo,
        Kind::Video,
        Kind::FieldDay,
    ];

    pub fn parse(s: &str) -> Option<Kind> {
        Kind::ALL.into_iter().find(|k| k.as_str() == s)
    }

    pub fn as_str(self) -> &'static str {
        match self {
            Kind::Observation => "observation",
            Kind::Nest => "nest",
            Kind::Visit => "nest_visit",
            Kind::Chick => "nest_chick",
            Kind::Photo => "photo",
            Kind::Video => "video",
            Kind::FieldDay => "field_day",
        }
    }

    pub fn table(self) -> &'static str {
        match self {
            Kind::Observation => "observations",
            Kind::Nest => "nests",
            Kind::Visit => "nest_visits",
            Kind::Chick => "nest_chicks",
            Kind::Photo => "photos",
            Kind::Video => "videos",
            Kind::FieldDay => "field_days",
        }
    }

    fn follows_nest_sector(self) -> bool {
        matches!(
            self,
            Kind::Nest | Kind::Visit | Kind::Chick | Kind::FieldDay
        )
    }
}

pub fn parse_kind(s: &str) -> ApiResult<Kind> {
    Kind::parse(s).ok_or_else(ApiError::not_found)
}

pub fn purge_at(deleted_at: &str) -> String {
    time::parse(deleted_at)
        .map(|d| time::fmt(d + Duration::days(TRASH_DAYS)))
        .unwrap_or_default()
}

pub struct Located {
    pub author_id: Option<String>,
    pub sector_id: Option<String>,
    pub deleted_at: Option<String>,
    pub parent_deleted_at: Option<String>,
    pub moderated: bool,
}

pub async fn moderated(
    conn: &mut SqliteConnection,
    kind: &str,
    id: &str,
    deleted_at: &str,
) -> Result<bool, sqlx::Error> {
    let n: i64 = sqlx::query_scalar(
        "SELECT COUNT(*) FROM reports WHERE target_type = ? AND target_id = ? AND status = 'actioned'
         AND resolution IN ('trash', 'trash_and_suspend') AND resolved_at >= ?",
    )
    .bind(kind)
    .bind(id)
    .bind(deleted_at)
    .fetch_one(conn)
    .await?;
    Ok(n > 0)
}

pub async fn locate(
    conn: &mut SqliteConnection,
    kind: Kind,
    id: &str,
) -> Result<Option<Located>, sqlx::Error> {
    let sql = match kind {
        Kind::Observation => "SELECT author_id, NULL AS sector_id, deleted_at, NULL AS parent_deleted_at FROM observations WHERE id = ?".to_string(),
        Kind::Nest => "SELECT author_id, sector_id, deleted_at, NULL AS parent_deleted_at FROM nests WHERE id = ?".to_string(),
        Kind::FieldDay => "SELECT author_id, sector_id, deleted_at, NULL AS parent_deleted_at FROM field_days WHERE id = ?".to_string(),
        Kind::Visit | Kind::Chick => format!(
            "SELECT c.author_id, n.sector_id, c.deleted_at, n.deleted_at AS parent_deleted_at FROM {} c JOIN nests n ON n.id = c.nest_id WHERE c.id = ?",
            kind.table()
        ),
        Kind::Photo | Kind::Video => format!(
            "SELECT p.author_id, NULL AS sector_id, p.deleted_at, COALESCE(o.deleted_at, n.deleted_at) AS parent_deleted_at FROM {} p LEFT JOIN observations o ON o.id = p.observation_id LEFT JOIN nests n ON n.id = p.nest_id WHERE p.id = ?",
            kind.table()
        ),
    };
    let row = sqlx::query(sqlx::AssertSqlSafe(sql))
        .bind(id)
        .fetch_optional(&mut *conn)
        .await?;
    let Some(r) = row else { return Ok(None) };
    let deleted_at: Option<String> = r.get("deleted_at");
    let moderated = match &deleted_at {
        Some(at) => moderated(conn, kind.as_str(), id, at).await?,
        None => false,
    };
    Ok(Some(Located {
        author_id: r.get("author_id"),
        sector_id: r.get("sector_id"),
        deleted_at,
        parent_deleted_at: r.get("parent_deleted_at"),
        moderated,
    }))
}

fn authorize(actor: &Actor, kind: Kind, loc: &Located, restore: bool) -> ApiResult<bool> {
    if restore && loc.moderated && !actor.is_admin() {
        return Err(ApiError::forbidden("forbidden"));
    }
    if actor.is_author(loc.author_id.as_deref()) {
        return Ok(false);
    }
    if restore && kind.follows_nest_sector() && actor.coordinates(loc.sector_id.as_deref()) {
        return Ok(true);
    }
    if actor.guard_any_content(loc.author_id.as_deref())? {
        return Ok(true);
    }
    Err(ApiError::forbidden("forbidden"))
}

pub async fn bump_parent(
    conn: &mut SqliteConnection,
    kind: Kind,
    id: &str,
) -> Result<(), sqlx::Error> {
    let row = sqlx::query(sqlx::AssertSqlSafe(format!(
        "SELECT observation_id, nest_id FROM {} WHERE id = ?",
        kind.table()
    )))
    .bind(id)
    .fetch_optional(&mut *conn)
    .await?;
    let Some(row) = row else { return Ok(()) };
    for (column, table) in [("observation_id", "observations"), ("nest_id", "nests")] {
        if let Some(parent) = row.get::<Option<String>, _>(column) {
            let seq = db::next_seq(&mut *conn).await?;
            sqlx::query(sqlx::AssertSqlSafe(format!(
                "UPDATE {table} SET seq = ? WHERE id = ?"
            )))
            .bind(seq)
            .bind(parent)
            .execute(&mut *conn)
            .await?;
        }
    }
    Ok(())
}

pub async fn trash_row(
    conn: &mut SqliteConnection,
    kind: Kind,
    id: &str,
    at: &str,
) -> Result<bool, sqlx::Error> {
    let trashed: Option<Option<String>> = sqlx::query_scalar(sqlx::AssertSqlSafe(format!(
        "SELECT deleted_at FROM {} WHERE id = ?",
        kind.table()
    )))
    .bind(id)
    .fetch_optional(&mut *conn)
    .await?;
    if !matches!(trashed, Some(None)) {
        return Ok(false);
    }
    match kind {
        Kind::Observation | Kind::Nest | Kind::Visit | Kind::Chick | Kind::FieldDay => {
            let seq = db::next_seq(&mut *conn).await?;
            sqlx::query(sqlx::AssertSqlSafe(format!(
                "UPDATE {} SET deleted_at = ?1, updated_at = ?1, seq = ?2 WHERE id = ?3",
                kind.table()
            )))
            .bind(at)
            .bind(seq)
            .bind(id)
            .execute(&mut *conn)
            .await?;
            if kind == Kind::Nest {
                crate::domain::nests::cascade_delete(&mut *conn, id, at).await?;
            }
        }
        Kind::Photo | Kind::Video => {
            let set_updated = if kind == Kind::Video {
                ", updated_at = ?1"
            } else {
                ""
            };
            sqlx::query(sqlx::AssertSqlSafe(format!(
                "UPDATE {} SET deleted_at = ?1{set_updated} WHERE id = ?2",
                kind.table()
            )))
            .bind(at)
            .bind(id)
            .execute(&mut *conn)
            .await?;
            bump_parent(&mut *conn, kind, id).await?;
        }
    }
    Ok(true)
}

pub async fn soft_delete_media(
    state: &AppState,
    actor: &Actor,
    kind: Kind,
    id: &str,
) -> ApiResult<()> {
    let mut tx = state.pool.begin_with("BEGIN IMMEDIATE").await?;
    crate::history::begin_as(&mut tx, actor, &state.clock.stamp()).await?;
    let loc = locate(&mut tx, kind, id)
        .await?
        .ok_or_else(ApiError::not_found)?;
    let foreign = authorize(actor, kind, &loc, false)?;
    if loc.deleted_at.is_some() {
        return Ok(());
    }
    let at = state.clock.stamp();
    let set_updated = if kind == Kind::Video {
        ", updated_at = ?1"
    } else {
        ""
    };
    sqlx::query(sqlx::AssertSqlSafe(format!(
        "UPDATE {} SET deleted_at = ?1{set_updated} WHERE id = ?2",
        kind.table()
    )))
    .bind(&at)
    .bind(id)
    .execute(&mut *tx)
    .await?;
    bump_parent(&mut tx, kind, id).await?;
    if foreign {
        admin_event(
            &mut tx,
            (&actor.id, &actor.pseudonym),
            "content_deleted",
            (kind.as_str(), id),
            &json!({ "author_id": loc.author_id }),
            &at,
        )
        .await?;
    }
    crate::history::commit(tx).await?;
    crate::stats::clear_cache();
    Ok(())
}

pub async fn restore(state: &AppState, actor: &Actor, kind: Kind, id: &str) -> ApiResult<()> {
    let mut tx = state.pool.begin_with("BEGIN IMMEDIATE").await?;
    crate::history::begin_as(&mut tx, actor, &state.clock.stamp()).await?;
    let loc = locate(&mut tx, kind, id)
        .await?
        .ok_or_else(ApiError::not_found)?;
    let stamp = loc.deleted_at.clone().ok_or_else(ApiError::not_found)?;
    let foreign = authorize(actor, kind, &loc, true)?;
    if loc.parent_deleted_at.is_some() {
        return Err(ApiError::invalid(
            "id",
            "the parent is still in the trash: restore it first",
        ));
    }
    let at = state.clock.stamp();
    match kind {
        Kind::Photo | Kind::Video => {
            let set_updated = if kind == Kind::Video {
                ", updated_at = ?1"
            } else {
                ""
            };
            sqlx::query(sqlx::AssertSqlSafe(format!(
                "UPDATE {} SET deleted_at = NULL{set_updated} WHERE id = ?2",
                kind.table()
            )))
            .bind(&at)
            .bind(id)
            .execute(&mut *tx)
            .await?;
            bump_parent(&mut tx, kind, id).await?;
        }
        _ => {
            if kind == Kind::FieldDay {
                field_day_clash(&mut tx, actor, id).await?;
            }
            restore_row(&mut tx, kind.table(), id, &at).await?;
            if kind == Kind::Nest {
                restore_children(&mut tx, id, &stamp, &at).await?;
            }
        }
    }
    if foreign && actor.edits_any_content() {
        admin_event(
            &mut tx,
            (&actor.id, &actor.pseudonym),
            "content_restored",
            (kind.as_str(), id),
            &json!({ "author_id": loc.author_id }),
            &at,
        )
        .await?;
    }
    crate::history::commit(tx).await?;
    crate::stats::clear_cache();
    Ok(())
}

async fn field_day_clash(conn: &mut SqliteConnection, actor: &Actor, id: &str) -> ApiResult<()> {
    let clash = sqlx::query(sqlx::AssertSqlSafe(format!(
        "{} WHERE f.deleted_at IS NULL AND f.id != ?1 AND f.author_id IS NOT NULL
         AND f.author_id = (SELECT author_id FROM field_days WHERE id = ?1)
         AND f.day = (SELECT day FROM field_days WHERE id = ?1)",
        crate::domain::field_days::SELECT
    )))
    .bind(id)
    .fetch_optional(&mut *conn)
    .await?;
    let Some(row) = clash else { return Ok(()) };
    let mut e = ApiError::conflict("field_day_exists");
    if crate::domain::field_days::visible_to(
        actor,
        row.get::<Option<String>, _>("author_id").as_deref(),
        row.get::<Option<String>, _>("sector_id").as_deref(),
    ) {
        e.server_record = Some(Box::new(crate::domain::field_days::view_json(&row)));
    }
    Err(e)
}

async fn restore_row(
    conn: &mut SqliteConnection,
    table: &str,
    id: &str,
    at: &str,
) -> Result<(), sqlx::Error> {
    let seq = db::next_seq(&mut *conn).await?;
    sqlx::query(sqlx::AssertSqlSafe(format!(
        "UPDATE {table} SET deleted_at = NULL, updated_at = ?, seq = ? WHERE id = ?"
    )))
    .bind(at)
    .bind(seq)
    .bind(id)
    .execute(conn)
    .await?;
    Ok(())
}

pub async fn restore_children(
    conn: &mut SqliteConnection,
    nest_id: &str,
    stamp: &str,
    at: &str,
) -> Result<(), sqlx::Error> {
    for table in ["nest_visits", "nest_chicks"] {
        let ids: Vec<String> = sqlx::query_scalar(sqlx::AssertSqlSafe(format!(
            "SELECT id FROM {table} WHERE nest_id = ? AND deleted_at = ?"
        )))
        .bind(nest_id)
        .bind(stamp)
        .fetch_all(&mut *conn)
        .await?;
        for id in ids {
            restore_row(&mut *conn, table, &id, at).await?;
        }
    }
    Ok(())
}

#[derive(Default)]
pub struct Files {
    pub photos: Vec<String>,
    pub videos: Vec<String>,
}

impl Files {
    pub fn merge(&mut self, other: Files) {
        self.photos.extend(other.photos);
        self.videos.extend(other.videos);
    }
}

pub async fn erase_video_files(store: &dyn PhotoStore, video_ids: &[String]) {
    for id in video_ids {
        let _ = store.delete(&video_key(id)).await;
        let _ = store.delete(&poster_key(id)).await;
        let _ = store.delete(&poster_thumb_key(id)).await;
    }
}

pub async fn remove_files(store: &dyn PhotoStore, files: &Files) {
    for id in &files.photos {
        let _ = store.delete(&full_key(id)).await;
        let _ = store.delete(&thumb_key(id)).await;
    }
    erase_video_files(store, &files.videos).await;
}

async fn media_ids(
    conn: &mut SqliteConnection,
    column: &str,
    id: &str,
) -> Result<Files, sqlx::Error> {
    let mut files = Files::default();
    for (table, out) in [("photos", &mut files.photos), ("videos", &mut files.videos)] {
        *out = sqlx::query_scalar(sqlx::AssertSqlSafe(format!(
            "SELECT id FROM {table} WHERE {column} = ?"
        )))
        .bind(id)
        .fetch_all(&mut *conn)
        .await?;
    }
    Ok(files)
}

async fn max_seq(
    conn: &mut SqliteConnection,
    table: &str,
    column: &str,
    id: &str,
) -> Result<Option<i64>, sqlx::Error> {
    sqlx::query_scalar(sqlx::AssertSqlSafe(format!(
        "SELECT MAX(seq) FROM {table} WHERE {column} = ?"
    )))
    .bind(id)
    .fetch_one(conn)
    .await
}

pub async fn erase_item(
    conn: &mut SqliteConnection,
    kind: Kind,
    id: &str,
    files: &mut Files,
    seq: &mut Option<i64>,
) -> Result<(), sqlx::Error> {
    match kind {
        Kind::Photo => files.photos.push(id.to_string()),
        Kind::Video => files.videos.push(id.to_string()),
        Kind::Observation => {
            files.merge(media_ids(conn, "observation_id", id).await?);
            *seq = (*seq).max(max_seq(conn, "observations", "id", id).await?);
        }
        Kind::Nest => {
            files.merge(media_ids(conn, "nest_id", id).await?);
            for table in ["nests", "nest_visits", "nest_chicks"] {
                let column = if table == "nests" { "id" } else { "nest_id" };
                *seq = (*seq).max(max_seq(conn, table, column, id).await?);
            }
        }
        Kind::Visit | Kind::Chick | Kind::FieldDay => {
            *seq = (*seq).max(max_seq(conn, kind.table(), "id", id).await?);
        }
    }
    sqlx::query(sqlx::AssertSqlSafe(format!(
        "DELETE FROM {} WHERE id = ?",
        kind.table()
    )))
    .bind(id)
    .execute(conn)
    .await?;
    Ok(())
}

pub async fn record_purge(
    conn: &mut SqliteConnection,
    seq: Option<i64>,
) -> Result<(), sqlx::Error> {
    if let Some(seq) = seq {
        sqlx::query(
            "UPDATE sync_purge SET purged_through_seq = MAX(purged_through_seq, ?) WHERE id = 1",
        )
        .bind(seq)
        .execute(conn)
        .await?;
    }
    Ok(())
}

pub async fn erase(
    pool: &SqlitePool,
    store: &dyn PhotoStore,
    items: &[(Kind, String)],
) -> Result<(), sqlx::Error> {
    let mut tx = pool.begin_with("BEGIN IMMEDIATE").await?;
    let mut files = Files::default();
    let mut seq = None;
    for (kind, id) in items {
        erase_item(&mut tx, *kind, id, &mut files, &mut seq).await?;
    }
    record_purge(&mut tx, seq).await?;
    tx.commit().await?;
    crate::stats::clear_cache();
    remove_files(store, &files).await;
    Ok(())
}

pub async fn purge_now(state: &AppState, actor: &Actor, kind: Kind, id: &str) -> ApiResult<()> {
    let mut tx = state.pool.begin_with("BEGIN IMMEDIATE").await?;
    let loc = locate(&mut tx, kind, id)
        .await?
        .ok_or_else(ApiError::not_found)?;
    if loc.deleted_at.is_none() {
        return Err(ApiError::not_found());
    }
    let foreign = authorize(actor, kind, &loc, false)?;
    if foreign && !actor.is_admin() {
        return Err(ApiError::grade_insufficient(Role::Admin));
    }
    let mut files = Files::default();
    let mut seq = None;
    erase_item(&mut tx, kind, id, &mut files, &mut seq).await?;
    record_purge(&mut tx, seq).await?;
    if foreign {
        admin_event(
            &mut tx,
            (&actor.id, &actor.pseudonym),
            "content_purged",
            (kind.as_str(), id),
            &json!({ "author_id": loc.author_id }),
            &state.clock.stamp(),
        )
        .await?;
    }
    tx.commit().await?;
    crate::stats::clear_cache();
    remove_files(state.photos.as_ref(), &files).await;
    Ok(())
}

pub async fn empty_mine(state: &AppState, actor: &Actor) -> ApiResult<()> {
    let mut items: Vec<(Kind, String)> = Vec::new();
    for kind in Kind::ALL {
        let ids: Vec<String> = sqlx::query_scalar(sqlx::AssertSqlSafe(format!(
            "SELECT id FROM {} WHERE author_id = ? AND deleted_at IS NOT NULL",
            kind.table()
        )))
        .bind(&actor.id)
        .fetch_all(&state.pool)
        .await?;
        items.extend(ids.into_iter().map(|id| (kind, id)));
    }
    erase(&state.pool, state.photos.as_ref(), &items).await?;
    Ok(())
}

const UNION: &str = "
SELECT 'observation' AS type, o.id AS id, o.author_id AS author_id, o.deleted_at AS deleted_at, NULL AS parent_type, NULL AS parent_id, NULL AS bytes, o.species AS species, o.observed_at AS label_date, 0 AS children FROM observations o WHERE o.deleted_at IS NOT NULL
UNION ALL
SELECT 'nest', n.id, n.author_id, n.deleted_at, NULL, NULL, NULL, n.species, CAST(n.season_year AS TEXT), (SELECT COUNT(*) FROM nest_visits v WHERE v.nest_id = n.id AND v.deleted_at = n.deleted_at) + (SELECT COUNT(*) FROM nest_chicks c WHERE c.nest_id = n.id AND c.deleted_at = n.deleted_at) FROM nests n WHERE n.deleted_at IS NOT NULL
UNION ALL
SELECT 'nest_visit', v.id, v.author_id, v.deleted_at, 'nest', v.nest_id, NULL, n.species, v.visited_at, 0 FROM nest_visits v JOIN nests n ON n.id = v.nest_id WHERE v.deleted_at IS NOT NULL AND (n.deleted_at IS NULL OR n.deleted_at <> v.deleted_at)
UNION ALL
SELECT 'nest_chick', c.id, c.author_id, c.deleted_at, 'nest', c.nest_id, NULL, n.species, c.created_at, 0 FROM nest_chicks c JOIN nests n ON n.id = c.nest_id WHERE c.deleted_at IS NOT NULL AND (n.deleted_at IS NULL OR n.deleted_at <> c.deleted_at)
UNION ALL
SELECT 'photo', p.id, p.author_id, p.deleted_at, CASE WHEN p.observation_id IS NOT NULL THEN 'observation' ELSE 'nest' END, COALESCE(p.observation_id, p.nest_id), p.bytes, NULL, p.created_at, 0 FROM photos p WHERE p.deleted_at IS NOT NULL
UNION ALL
SELECT 'video', v.id, v.author_id, v.deleted_at, CASE WHEN v.observation_id IS NOT NULL THEN 'observation' ELSE 'nest' END, COALESCE(v.observation_id, v.nest_id), v.bytes + v.poster_bytes, NULL, v.created_at, 0 FROM videos v WHERE v.deleted_at IS NOT NULL AND v.status = 'ready'
UNION ALL
SELECT 'field_day', d.id, d.author_id, d.deleted_at, NULL, NULL, NULL, NULL, d.day, 0 FROM field_days d WHERE d.deleted_at IS NOT NULL
";

pub struct ListFilter {
    pub kind: Option<Kind>,
    pub author_id: Option<String>,
    pub limit: i64,
    pub cursor: Option<(String, String)>,
}

fn french_date(s: &str) -> String {
    match (s.get(8..10), s.get(5..7), s.get(0..4)) {
        (Some(d), Some(m), Some(y)) if s.len() >= 10 => format!("{d}/{m}/{y}"),
        _ => s.to_string(),
    }
}

fn species_label(code: Option<&str>) -> String {
    code.and_then(|c| SPECIES.iter().find(|(k, _)| *k == c))
        .map_or("Busard", |(_, l)| *l)
        .to_string()
}

pub fn label(kind: &str, species: Option<&str>, date: &str) -> String {
    match kind {
        "observation" => format!("{}, {}", species_label(species), french_date(date)),
        "nest" => format!("Nid, {}, {date}", species_label(species)),
        "nest_visit" => format!("Visite de nid, {}", french_date(date)),
        "nest_chick" => format!("Poussin, {}", french_date(date)),
        "photo" => format!("Photo, {}", french_date(date)),
        "field_day" => format!("Journée de terrain du {}", french_date(date)),
        _ => format!("Vidéo, {}", french_date(date)),
    }
}

pub async fn list(
    conn: &mut SqliteConnection,
    f: &ListFilter,
) -> Result<(Vec<Value>, Option<(String, String)>), sqlx::Error> {
    let mut qb = sqlx::QueryBuilder::<sqlx::Sqlite>::new(
        "SELECT t.*, u.pseudonym AS author_pseudonym FROM (",
    );
    qb.push(UNION);
    qb.push(") t LEFT JOIN users u ON u.id = t.author_id WHERE 1 = 1");
    if let Some(k) = f.kind {
        qb.push(" AND t.type = ").push_bind(k.as_str());
    }
    if let Some(a) = &f.author_id {
        qb.push(" AND t.author_id = ").push_bind(a.clone());
    }
    if let Some((at, id)) = &f.cursor {
        qb.push(" AND (t.deleted_at, t.id) < (")
            .push_bind(at.clone())
            .push(", ")
            .push_bind(id.clone())
            .push(")");
    }
    qb.push(" ORDER BY t.deleted_at DESC, t.id DESC LIMIT ")
        .push_bind(f.limit + 1);
    let rows = qb.build().fetch_all(conn).await?;
    let more = rows.len() as i64 > f.limit;
    let mut items = Vec::new();
    let mut last = None;
    for r in rows.iter().take(f.limit as usize) {
        let kind: String = r.get("type");
        let id: String = r.get("id");
        let deleted_at: String = r.get("deleted_at");
        let date: String = r.get::<Option<String>, _>("label_date").unwrap_or_default();
        let url_thumb = match kind.as_str() {
            "photo" => Some(format!("/api/v1/photos/{id}?size=thumb")),
            "video" => Some(format!("/api/v1/videos/{id}/poster?size=thumb")),
            _ => None,
        };
        items.push(json!({
            "type": kind,
            "id": id,
            "author_id": r.get::<Option<String>, _>("author_id"),
            "author_pseudonym": r.get::<Option<String>, _>("author_pseudonym"),
            "label": label(&kind, r.get::<Option<String>, _>("species").as_deref(), &date),
            "deleted_at": deleted_at,
            "purge_at": purge_at(&deleted_at),
            "parent_type": r.get::<Option<String>, _>("parent_type"),
            "parent_id": r.get::<Option<String>, _>("parent_id"),
            "bytes": r.get::<Option<i64>, _>("bytes"),
            "url_thumb": url_thumb,
            "children_count": r.get::<i64, _>("children"),
        }));
        last = Some((deleted_at, id));
    }
    Ok((items, if more { last } else { None }))
}

pub async fn count(conn: &mut SqliteConnection) -> Result<i64, sqlx::Error> {
    sqlx::query_scalar(sqlx::AssertSqlSafe(format!(
        "SELECT COUNT(*) FROM ({UNION})"
    )))
    .fetch_one(conn)
    .await
}
