pub mod labels;

use crate::app::AppState;
use crate::auth::accounts::admin_event;
use crate::db;
use crate::domain::actor::Actor;
use crate::domain::observations::next_version;
use crate::domain::spec::{self, Spec, Ty, bind_json};
use crate::error::{ApiError, ApiResult};
use crate::trash::{self, Kind};
use axum::http::StatusCode;
use labels::{Fmt, fields, kind_label, text};
use serde_json::{Map, Value, json};
use sqlx::{Row, Sqlite, SqliteConnection, Transaction};
use std::collections::HashMap;

pub const VIA_ADMIN: &str = "admin";
pub const BULK_MAX: usize = 5000;

pub async fn begin(
    conn: &mut SqliteConnection,
    actor: &Actor,
    via: &str,
    at: &str,
) -> Result<(), sqlx::Error> {
    if cfg!(debug_assertions) {
        let open: i64 = sqlx::query_scalar("SELECT COUNT(*) FROM change_context")
            .fetch_one(&mut *conn)
            .await?;
        assert_eq!(
            open, 0,
            "a change context was left open by an earlier write"
        );
    }
    let id = (!actor.id.is_empty()).then_some(actor.id.as_str());
    sqlx::query(
        "INSERT OR REPLACE INTO change_context (id, actor_id, actor_role, via, at) VALUES (1, ?, ?, ?, ?)",
    )
    .bind(id)
    .bind(id.map(|_| actor.role.as_str()))
    .bind(via)
    .bind(at)
    .execute(conn)
    .await?;
    Ok(())
}

pub async fn begin_as(
    conn: &mut SqliteConnection,
    actor: &Actor,
    at: &str,
) -> Result<(), sqlx::Error> {
    begin(conn, actor, actor.via, at).await
}

pub struct Target<'a> {
    pub kind: Kind,
    pub id: &'a str,
    pub reverted_to: Option<i64>,
    pub reason: Option<&'a str>,
    pub batch_id: Option<&'a str>,
}

pub async fn target(conn: &mut SqliteConnection, t: &Target<'_>) -> Result<(), sqlx::Error> {
    sqlx::query(
        "UPDATE change_context SET entity_type = ?, entity_id = ?, kind = 'revert', reverted_to = ?, reason = ?, batch_id = ? WHERE id = 1",
    )
    .bind(t.kind.as_str())
    .bind(t.id)
    .bind(t.reverted_to)
    .bind(t.reason)
    .bind(t.batch_id)
    .execute(conn)
    .await?;
    Ok(())
}

pub async fn end(conn: &mut SqliteConnection) -> Result<(), sqlx::Error> {
    sqlx::query("DELETE FROM change_context")
        .execute(conn)
        .await?;
    Ok(())
}

pub async fn commit(mut tx: Transaction<'_, Sqlite>) -> Result<(), sqlx::Error> {
    end(&mut tx).await?;
    tx.commit().await
}

pub fn can_revert(actor: &Actor, _kind: Kind) -> bool {
    actor.manages_content()
}

fn require_revert(actor: &Actor, kind: Kind) -> ApiResult<()> {
    if can_revert(actor, kind) {
        Ok(())
    } else if actor.edits_any_content() {
        Err(ApiError::forbidden("mfa_enrolment_required"))
    } else {
        Err(ApiError::forbidden("forbidden"))
    }
}

pub fn spec_of(kind: Kind) -> Option<&'static Spec> {
    match kind {
        Kind::Observation => Some(spec::observation()),
        Kind::Nest => Some(spec::nest()),
        Kind::Visit => Some(spec::visit()),
        Kind::Chick => Some(spec::chick()),
        Kind::FieldDay => Some(spec::field_day()),
        Kind::Photo | Kind::Video => None,
    }
}

pub fn api_snapshot(kind: Kind, raw: &Value) -> Value {
    let mut m = raw.as_object().cloned().unwrap_or_default();
    if let Some(sp) = spec_of(kind) {
        for f in &sp.fields {
            if matches!(f.ty, Ty::Bool)
                && let Some(n) = m.get(f.name).and_then(Value::as_i64)
            {
                m.insert(f.name.into(), Value::Bool(n != 0));
            }
        }
    }
    Value::Object(m)
}

fn same(fmt: &Fmt, a: &Value, b: &Value) -> bool {
    match (fmt, a.as_f64(), b.as_f64()) {
        (Fmt::Bool, _, _) => text(fmt, a) == text(fmt, b),
        (_, Some(x), Some(y)) => x == y,
        _ => {
            let blank = |v: &Value| v.is_null() || v.as_str() == Some("");
            a == b || (blank(a) && blank(b))
        }
    }
}

pub fn changes(kind: Kind, before: &Value, after: &Value) -> Vec<Value> {
    fields(kind)
        .iter()
        .filter_map(|(field, label, fmt)| {
            let b = before.get(*field).cloned().unwrap_or(Value::Null);
            let a = after.get(*field).cloned().unwrap_or(Value::Null);
            (!same(fmt, &b, &a)).then(|| {
                json!({
                    "field": field,
                    "label": label,
                    "before": b,
                    "after": a,
                    "before_text": text(fmt, &b),
                    "after_text": text(fmt, &a),
                })
            })
        })
        .collect()
}

async fn name_sectors(conn: &mut SqliteConnection, list: &mut [Value]) -> Result<(), sqlx::Error> {
    for c in list.iter_mut().filter(|c| c["field"] == "sector_id") {
        for (raw, text) in [("before", "before_text"), ("after", "after_text")] {
            if let Some(id) = c[raw].as_str() {
                let name: Option<String> =
                    sqlx::query_scalar("SELECT name FROM sectors WHERE id = ?")
                        .bind(id)
                        .fetch_optional(&mut *conn)
                        .await?;
                c[text] = Value::from(name.unwrap_or_else(|| "secteur supprimé".into()));
            }
        }
    }
    Ok(())
}

fn summary(kind: &str, reverted_to: Option<i64>, changes: &[Value]) -> String {
    let parts: Vec<String> = changes
        .iter()
        .map(|c| {
            format!(
                "{} : {} → {}",
                c["label"].as_str().unwrap_or_default(),
                c["before_text"].as_str().unwrap_or_default(),
                c["after_text"].as_str().unwrap_or_default()
            )
        })
        .collect();
    match (kind, parts.is_empty()) {
        ("update", false) => parts.join(" ; "),
        (_, true) => kind_label(kind, reverted_to),
        _ => format!("{} ; {}", kind_label(kind, reverted_to), parts.join(" ; ")),
    }
}

struct Located {
    author_id: Option<String>,
    sector_id: Option<String>,
    deleted: bool,
}

async fn locate(
    conn: &mut SqliteConnection,
    kind: Kind,
    id: &str,
) -> Result<Option<Located>, sqlx::Error> {
    let sql = match kind {
        Kind::Observation => {
            "SELECT author_id, sector_id, deleted_at FROM observations WHERE id = ?".to_string()
        }
        Kind::Nest => "SELECT author_id, sector_id, deleted_at FROM nests WHERE id = ?".to_string(),
        Kind::Visit | Kind::Chick => format!(
            "SELECT c.author_id, n.sector_id, c.deleted_at FROM {} c JOIN nests n ON n.id = c.nest_id WHERE c.id = ?",
            kind.table()
        ),
        Kind::FieldDay => {
            "SELECT author_id, sector_id, deleted_at FROM field_days WHERE id = ?".to_string()
        }
        Kind::Photo | Kind::Video => format!(
            "SELECT author_id, NULL AS sector_id, deleted_at FROM {} WHERE id = ?",
            kind.table()
        ),
    };
    let row = sqlx::query(sqlx::AssertSqlSafe(sql))
        .bind(id)
        .fetch_optional(conn)
        .await?;
    Ok(row.map(|r| Located {
        author_id: r.get("author_id"),
        sector_id: r.get("sector_id"),
        deleted: r.get::<Option<String>, _>("deleted_at").is_some(),
    }))
}

async fn authorize_read(
    conn: &mut SqliteConnection,
    viewer: &Actor,
    kind: Kind,
    id: &str,
) -> ApiResult<()> {
    let loc = locate(conn, kind, id)
        .await?
        .ok_or_else(ApiError::not_found)?;
    let author = viewer.is_author(loc.author_id.as_deref());
    if !author && !viewer.privileged_on(loc.sector_id.as_deref()) {
        return Err(if loc.deleted {
            ApiError::not_found()
        } else {
            ApiError::forbidden("forbidden")
        });
    }
    Ok(())
}

struct Names {
    viewer: String,
    cache: HashMap<String, Option<String>>,
}

impl Names {
    fn new(viewer: &Actor) -> Names {
        Names {
            viewer: viewer.id.clone(),
            cache: HashMap::new(),
        }
    }

    async fn of(
        &mut self,
        conn: &mut SqliteConnection,
        actor_id: Option<&str>,
    ) -> Result<Option<String>, sqlx::Error> {
        let Some(id) = actor_id else { return Ok(None) };
        if let Some(hit) = self.cache.get(id) {
            return Ok(hit.clone());
        }
        let name = if crate::moderation::is_blocked(conn, &self.viewer, Some(id)).await? {
            None
        } else {
            sqlx::query_scalar(
                "SELECT pseudonym FROM users WHERE id = ? AND deletion_due_at IS NULL",
            )
            .bind(id)
            .fetch_optional(&mut *conn)
            .await?
        };
        self.cache.insert(id.to_string(), name.clone());
        Ok(name)
    }
}

const COLUMNS: &str = "id, entity_type, entity_id, version, kind, snapshot, actor_id, actor_role, via, reason, reverted_to, batch_id, created_at";

async fn item(
    conn: &mut SqliteConnection,
    names: &mut Names,
    row: &sqlx::sqlite::SqliteRow,
    previous: Option<&Value>,
) -> Result<Value, sqlx::Error> {
    let kind = Kind::parse(row.get::<String, _>("entity_type").as_str()).unwrap_or(Kind::Photo);
    let snapshot = api_snapshot(kind, &parse(row.get("snapshot")));
    let change_kind: String = row.get("kind");
    let reverted_to: Option<i64> = row.get("reverted_to");
    let mut list = previous.map_or_else(Vec::new, |p| changes(kind, p, &snapshot));
    name_sectors(conn, &mut list).await?;
    let actor_id: Option<String> = row.get("actor_id");
    Ok(json!({
        "entity_type": kind.as_str(),
        "entity_id": row.get::<String, _>("entity_id"),
        "version": row.get::<i64, _>("version"),
        "kind": change_kind,
        "label": kind_label(&change_kind, reverted_to),
        "summary": summary(&change_kind, reverted_to, &list),
        "created_at": row.get::<String, _>("created_at"),
        "actor_pseudonym": names.of(conn, actor_id.as_deref()).await?,
        "actor_id": actor_id,
        "actor_role": row.get::<Option<String>, _>("actor_role"),
        "via": row.get::<String, _>("via"),
        "reason": row.get::<Option<String>, _>("reason"),
        "reverted_to": reverted_to,
        "batch_id": row.get::<Option<String>, _>("batch_id"),
        "changes": list,
    }))
}

fn parse(raw: String) -> Value {
    serde_json::from_str(&raw).unwrap_or(Value::Null)
}

async fn snapshot_of(
    conn: &mut SqliteConnection,
    kind: Kind,
    id: &str,
    version: i64,
) -> Result<Option<Value>, sqlx::Error> {
    let raw: Option<String> = sqlx::query_scalar(
        "SELECT snapshot FROM content_versions WHERE entity_type = ? AND entity_id = ? AND version = ?",
    )
    .bind(kind.as_str())
    .bind(id)
    .bind(version)
    .fetch_optional(conn)
    .await?;
    Ok(raw.map(parse))
}

async fn latest(
    conn: &mut SqliteConnection,
    kind: Kind,
    id: &str,
) -> Result<Option<(i64, Value)>, sqlx::Error> {
    let row = sqlx::query(
        "SELECT version, snapshot FROM content_versions WHERE entity_type = ? AND entity_id = ? ORDER BY version DESC LIMIT 1",
    )
    .bind(kind.as_str())
    .bind(id)
    .fetch_optional(conn)
    .await?;
    Ok(row.map(|r| (r.get("version"), parse(r.get("snapshot")))))
}

pub async fn list(state: &AppState, viewer: &Actor, kind: Kind, id: &str) -> ApiResult<Value> {
    let mut conn = state.pool.acquire().await?;
    authorize_read(&mut conn, viewer, kind, id).await?;
    let rows = sqlx::query(sqlx::AssertSqlSafe(format!(
        "SELECT {COLUMNS} FROM content_versions WHERE entity_type = ? AND entity_id = ? ORDER BY version"
    )))
    .bind(kind.as_str())
    .bind(id)
    .fetch_all(&mut *conn)
    .await?;
    let mut names = Names::new(viewer);
    let mut items = Vec::with_capacity(rows.len());
    let mut previous: Option<Value> = None;
    for row in &rows {
        let it = item(&mut conn, &mut names, row, previous.as_ref()).await?;
        previous = Some(api_snapshot(kind, &parse(row.get("snapshot"))));
        items.push(it);
    }
    items.reverse();
    let current = rows.last().map(|r| r.get::<i64, _>("version"));
    Ok(json!({
        "entity_type": kind.as_str(),
        "entity_id": id,
        "current_version": current,
        "can_revert": can_revert(viewer, kind),
        "items": items,
    }))
}

pub async fn get(
    state: &AppState,
    viewer: &Actor,
    kind: Kind,
    id: &str,
    version: i64,
    compare_to: Option<i64>,
) -> ApiResult<Value> {
    let mut conn = state.pool.acquire().await?;
    authorize_read(&mut conn, viewer, kind, id).await?;
    let row = sqlx::query(sqlx::AssertSqlSafe(format!(
        "SELECT {COLUMNS} FROM content_versions WHERE entity_type = ? AND entity_id = ? AND version = ?"
    )))
    .bind(kind.as_str())
    .bind(id)
    .bind(version)
    .fetch_optional(&mut *conn)
    .await?
    .ok_or_else(ApiError::not_found)?;
    let base = compare_to.unwrap_or(version - 1);
    let other = if base >= 1 {
        let s = snapshot_of(&mut conn, kind, id, base).await?;
        if compare_to.is_some() && s.is_none() {
            return Err(ApiError::invalid("compare_to", "unknown version"));
        }
        s.map(|s| api_snapshot(kind, &s))
    } else {
        None
    };
    let mut names = Names::new(viewer);
    let mut out = item(&mut conn, &mut names, &row, other.as_ref()).await?;
    let current = latest(&mut conn, kind, id).await?.map(|(v, _)| v);
    out["snapshot"] = api_snapshot(kind, &parse(row.get("snapshot")));
    out["compare_to"] = other.as_ref().map_or(Value::Null, |_| Value::from(base));
    out["current_version"] = current.map_or(Value::Null, Value::from);
    Ok(out)
}

pub fn parse_if_match(headers: &axum::http::HeaderMap) -> ApiResult<i64> {
    let raw = headers.get(axum::http::header::IF_MATCH).ok_or_else(|| {
        ApiError::code(StatusCode::PRECONDITION_REQUIRED, "precondition_required")
    })?;
    raw.to_str()
        .ok()
        .map(|s| s.trim().trim_start_matches("W/").trim_matches('"'))
        .and_then(|s| s.parse::<i64>().ok())
        .ok_or_else(|| ApiError::invalid("If-Match", "expected the current version number"))
}

async fn apply(
    conn: &mut SqliteConnection,
    actor: &Actor,
    kind: Kind,
    id: &str,
    to: i64,
    at: &str,
) -> ApiResult<()> {
    let (_, current) = latest(conn, kind, id)
        .await?
        .ok_or_else(ApiError::not_found)?;
    let target = if to == 0 {
        current.clone()
    } else {
        snapshot_of(conn, kind, id, to)
            .await?
            .ok_or_else(ApiError::not_found)?
    };
    let was_deleted = current["deleted_at"].as_str().map(str::to_string);
    let want_deleted = to == 0 || !target["deleted_at"].is_null();
    if let Some(at) = was_deleted.as_deref()
        && !want_deleted
        && !actor.is_admin()
        && crate::trash::moderated(conn, kind.as_str(), id, at).await?
    {
        return Err(ApiError::forbidden("forbidden"));
    }
    let deleted_at = if want_deleted {
        Value::String(was_deleted.clone().unwrap_or_else(|| at.to_string()))
    } else {
        Value::Null
    };
    let Some(sp) = spec_of(kind) else {
        let extra = if kind == Kind::Video {
            ", updated_at = ?2"
        } else {
            ""
        };
        sqlx::query(sqlx::AssertSqlSafe(format!(
            "UPDATE {} SET deleted_at = ?1{extra} WHERE id = ?3",
            kind.table()
        )))
        .bind(deleted_at.as_str())
        .bind(at)
        .bind(id)
        .execute(&mut *conn)
        .await?;
        trash::bump_parent(conn, kind, id).await?;
        return Ok(());
    };
    let mut vals = Map::new();
    if to > 0 {
        for f in &sp.fields {
            if !matches!(f.name, "id" | "created_at" | "updated_at" | "deleted_at") {
                vals.insert(
                    f.name.into(),
                    target.get(f.name).cloned().unwrap_or(Value::Null),
                );
            }
        }
        if kind == Kind::Chick {
            for k in ["age_days", "birth_on"] {
                vals.insert(k.into(), target.get(k).cloned().unwrap_or(Value::Null));
            }
        }
    }
    vals.insert("deleted_at".into(), deleted_at.clone());
    if kind == Kind::FieldDay && !want_deleted {
        let day = vals
            .get("day")
            .cloned()
            .unwrap_or_else(|| current["day"].clone());
        let taken: bool = sqlx::query_scalar(
            "SELECT EXISTS (SELECT 1 FROM field_days WHERE author_id = (SELECT author_id FROM field_days WHERE id = ?1) AND day = ?2 AND deleted_at IS NULL AND id <> ?1)",
        )
        .bind(id)
        .bind(day.as_str())
        .fetch_one(&mut *conn)
        .await?;
        if taken {
            return Err(ApiError::code(StatusCode::CONFLICT, "field_day_exists")
                .detail("another field day of this member already covers that date"));
        }
    }
    if kind == Kind::Observation
        && let Some(nest) = vals.get("nest_id").and_then(Value::as_str)
    {
        let n: i64 = sqlx::query_scalar("SELECT COUNT(*) FROM nests WHERE id = ?")
            .bind(nest)
            .fetch_one(&mut *conn)
            .await?;
        if n == 0 {
            vals.insert("nest_id".into(), Value::Null);
        }
    }
    if to > 0 && matches!(kind, Kind::Observation | Kind::Nest) {
        let p = crate::geo::place(
            conn,
            vals["lat"].as_f64().unwrap_or(0.0),
            vals["lon"].as_f64().unwrap_or(0.0),
        )
        .await?;
        vals.insert(
            "region_code".into(),
            p.region_code.map_or(Value::Null, Value::from),
        );
        vals.insert(
            "departement_code".into(),
            p.departement_code.map_or(Value::Null, Value::from),
        );
        vals.insert(
            "sector_id".into(),
            p.sector_id.map_or(Value::Null, Value::from),
        );
    }
    let stored: String = sqlx::query_scalar(sqlx::AssertSqlSafe(format!(
        "SELECT updated_at FROM {} WHERE id = ?",
        sp.table
    )))
    .bind(id)
    .fetch_one(&mut *conn)
    .await?;
    vals.insert("updated_at".into(), Value::String(next_version(&stored)));
    vals.insert("updated_by".into(), Value::from(actor.id.clone()));
    vals.insert("seq".into(), Value::from(db::next_seq(conn).await?));
    let sets: Vec<String> = vals.keys().map(|k| format!("{k} = ?")).collect();
    let sql = format!("UPDATE {} SET {} WHERE id = ?", sp.table, sets.join(", "));
    let mut q = sqlx::query(sqlx::AssertSqlSafe(sql));
    for v in vals.values() {
        q = bind_json(q, v);
    }
    q.bind(id).execute(&mut *conn).await?;
    if kind == Kind::Nest {
        let from = current["status"].as_str().unwrap_or_default();
        let to_status = vals
            .get("status")
            .and_then(Value::as_str)
            .unwrap_or(from)
            .to_string();
        if from != to_status {
            sqlx::query(
                "INSERT INTO nest_status_events (id, nest_id, from_status, to_status, changed_at, actor_id, note) VALUES (?, ?, ?, ?, ?, ?, ?)",
            )
            .bind(uuid::Uuid::now_v7().to_string())
            .bind(id)
            .bind(from)
            .bind(&to_status)
            .bind(at)
            .bind(&actor.id)
            .bind(format!("Retour à la version {to}"))
            .execute(&mut *conn)
            .await?;
        }
        match (&was_deleted, want_deleted) {
            (None, true) => crate::domain::nests::cascade_delete(conn, id, at).await?,
            (Some(stamp), false) => trash::restore_children(conn, id, stamp, at).await?,
            _ => {}
        }
    }
    Ok(())
}

async fn version_count(
    conn: &mut SqliteConnection,
    kind: Kind,
    id: &str,
) -> Result<i64, sqlx::Error> {
    sqlx::query_scalar(
        "SELECT COALESCE(MAX(version), 0) FROM content_versions WHERE entity_type = ? AND entity_id = ?",
    )
    .bind(kind.as_str())
    .bind(id)
    .fetch_one(conn)
    .await
}

pub async fn revert(
    state: &AppState,
    actor: &Actor,
    kind: Kind,
    id: &str,
    to: i64,
    expected: i64,
    reason: Option<&str>,
) -> ApiResult<Value> {
    require_revert(actor, kind)?;
    let at = state.clock.stamp();
    let mut tx = state.pool.begin_with("BEGIN IMMEDIATE").await?;
    let current = version_count(&mut tx, kind, id).await?;
    if current == 0 {
        return Err(ApiError::not_found());
    }
    if expected != current {
        drop(tx);
        let mut e = ApiError::stale(list(state, actor, kind, id).await?);
        e.status = StatusCode::PRECONDITION_FAILED;
        return Err(e);
    }
    if to < 1 || to > current {
        return Err(ApiError::not_found());
    }
    if to == current {
        return Err(ApiError::conflict("version_is_current"));
    }
    begin(&mut tx, actor, VIA_ADMIN, &at).await?;
    target(
        &mut tx,
        &Target {
            kind,
            id,
            reverted_to: Some(to),
            reason,
            batch_id: None,
        },
    )
    .await?;
    apply(&mut tx, actor, kind, id, to, &at).await?;
    let created = version_count(&mut tx, kind, id).await?;
    if created == current {
        return Err(ApiError::conflict("version_is_current"));
    }
    let author: Option<String> = sqlx::query_scalar(sqlx::AssertSqlSafe(format!(
        "SELECT author_id FROM {} WHERE id = ?",
        kind.table()
    )))
    .bind(id)
    .fetch_optional(&mut *tx)
    .await?
    .flatten();
    admin_event(
        &mut tx,
        (&actor.id, &actor.pseudonym),
        "content_reverted",
        (kind.as_str(), id),
        &json!({ "to_version": to, "new_version": created, "author_id": author, "reason": reason }),
        &at,
    )
    .await?;
    commit(tx).await?;
    crate::stats::clear_cache();
    get(state, actor, kind, id, created, None).await
}

pub struct BulkRequest {
    pub actor_id: String,
    pub since: String,
    pub until: Option<String>,
    pub dry_run: bool,
    pub expected_count: Option<usize>,
    pub reason: Option<String>,
}

struct Planned {
    kind: Kind,
    id: String,
    from: i64,
    to: i64,
    action: &'static str,
    others_after: bool,
    changes: Vec<Value>,
    label: String,
}

fn entity_label(kind: Kind, snapshot: &Value) -> String {
    let date_key = match kind {
        Kind::Observation => "observed_at",
        Kind::Nest => "season_year",
        Kind::Visit => "visited_at",
        Kind::FieldDay => "day",
        _ => "created_at",
    };
    let date = match &snapshot[date_key] {
        Value::String(s) => s.clone(),
        Value::Null => String::new(),
        v => v.to_string(),
    };
    trash::label(kind.as_str(), snapshot["species"].as_str(), &date)
}

const ORDER: [Kind; 7] = [
    Kind::Nest,
    Kind::Observation,
    Kind::Visit,
    Kind::Chick,
    Kind::FieldDay,
    Kind::Photo,
    Kind::Video,
];

async fn plan(conn: &mut SqliteConnection, req: &BulkRequest) -> ApiResult<Vec<Planned>> {
    let rows = sqlx::query(
        "SELECT entity_type, entity_id, MIN(version) AS first FROM content_versions
         WHERE actor_id = ?1 AND created_at >= ?2 AND (?3 IS NULL OR created_at < ?3) AND kind <> 'initial' AND via <> 'system'
         GROUP BY entity_type, entity_id ORDER BY MIN(id)",
    )
    .bind(&req.actor_id)
    .bind(&req.since)
    .bind(&req.until)
    .fetch_all(&mut *conn)
    .await?;
    if rows.len() > BULK_MAX {
        return Err(
            ApiError::code(StatusCode::UNPROCESSABLE_ENTITY, "too_many_changes")
                .detail(format!("more than {BULK_MAX} items: narrow the period")),
        );
    }
    let mut out = Vec::new();
    for row in rows {
        let Some(kind) = Kind::parse(row.get::<String, _>("entity_type").as_str()) else {
            continue;
        };
        let id: String = row.get("entity_id");
        let first: i64 = row.get("first");
        let Some((from, current)) = latest(conn, kind, &id).await? else {
            continue;
        };
        let to = first - 1;
        let others_after: bool = sqlx::query_scalar(
            "SELECT EXISTS (SELECT 1 FROM content_versions WHERE entity_type = ? AND entity_id = ? AND version > ? AND actor_id IS NOT ?)",
        )
        .bind(kind.as_str())
        .bind(&id)
        .bind(first)
        .bind(&req.actor_id)
        .fetch_one(&mut *conn)
        .await?;
        let cur_deleted = !current["deleted_at"].is_null();
        let (target, target_deleted) = if to == 0 {
            (current.clone(), true)
        } else {
            let Some(t) = snapshot_of(conn, kind, &id, to).await? else {
                continue;
            };
            let d = !t["deleted_at"].is_null();
            (t, d)
        };
        let cur_api = api_snapshot(kind, &current);
        let mut list = if to == 0 {
            Vec::new()
        } else {
            changes(kind, &cur_api, &api_snapshot(kind, &target))
        };
        name_sectors(conn, &mut list).await?;
        let action = match (cur_deleted, target_deleted) {
            (false, true) => "trash",
            (true, false) => "restore",
            _ if list.is_empty() => continue,
            _ => "revert",
        };
        out.push(Planned {
            kind,
            id,
            from,
            to,
            action,
            others_after,
            changes: list,
            label: entity_label(kind, &cur_api),
        });
    }
    out.sort_by_key(|p| ORDER.iter().position(|k| *k == p.kind));
    Ok(out)
}

pub async fn bulk_revert(state: &AppState, actor: &Actor, req: BulkRequest) -> ApiResult<Value> {
    actor.require_admin_session()?;
    let at = state.clock.stamp();
    let mut tx = state.pool.begin_with("BEGIN IMMEDIATE").await?;
    let planned = plan(&mut tx, &req).await?;
    let items: Vec<Value> = planned
        .iter()
        .map(|p| {
            json!({
                "entity_type": p.kind.as_str(),
                "entity_id": p.id,
                "label": p.label,
                "from_version": p.from,
                "to_version": p.to,
                "action": p.action,
                "later_changes_by_others": p.others_after,
                "changes": p.changes,
            })
        })
        .collect();
    if req.dry_run {
        return Ok(
            json!({ "dry_run": true, "count": items.len(), "batch_id": null, "items": items }),
        );
    }
    if req.expected_count != Some(items.len()) {
        return Err(ApiError::conflict("preview_outdated")
            .detail(format!("{} items now match: preview again", items.len())));
    }
    let batch = uuid::Uuid::now_v7().to_string();
    begin(&mut tx, actor, VIA_ADMIN, &at).await?;
    for p in &planned {
        target(
            &mut tx,
            &Target {
                kind: p.kind,
                id: &p.id,
                reverted_to: Some(p.to),
                reason: req.reason.as_deref(),
                batch_id: Some(&batch),
            },
        )
        .await?;
        apply(&mut tx, actor, p.kind, &p.id, p.to, &at).await?;
    }
    if !planned.is_empty() {
        admin_event(
            &mut tx,
            (&actor.id, &actor.pseudonym),
            "content_bulk_reverted",
            ("user", &req.actor_id),
            &json!({ "since": req.since, "until": req.until, "count": planned.len(), "batch_id": batch, "reason": req.reason }),
            &at,
        )
        .await?;
    }
    commit(tx).await?;
    crate::stats::clear_cache();
    Ok(json!({ "dry_run": false, "count": items.len(), "batch_id": batch, "items": items }))
}

pub struct FeedFilter {
    pub actor_id: Option<String>,
    pub kind: Option<Kind>,
    pub from: Option<String>,
    pub to: Option<String>,
    pub cursor: Option<(String, String)>,
    pub limit: i64,
}

pub async fn feed(state: &AppState, viewer: &Actor, f: FeedFilter) -> ApiResult<Value> {
    viewer.require_admin_session()?;
    let mut conn = state.pool.acquire().await?;
    let mut qb = sqlx::QueryBuilder::<Sqlite>::new(format!(
        "SELECT {COLUMNS} FROM content_versions WHERE kind <> 'initial'"
    ));
    if let Some(a) = &f.actor_id {
        qb.push(" AND actor_id = ").push_bind(a.clone());
    }
    if let Some(k) = f.kind {
        qb.push(" AND entity_type = ").push_bind(k.as_str());
    }
    if let Some(from) = &f.from {
        qb.push(" AND created_at >= ").push_bind(from.clone());
    }
    if let Some(to) = &f.to {
        qb.push(" AND created_at < ").push_bind(to.clone());
    }
    if let Some((at, id)) = &f.cursor {
        let id: i64 = id
            .parse()
            .map_err(|_| ApiError::invalid("cursor", "invalid cursor"))?;
        qb.push(" AND (created_at < ")
            .push_bind(at.clone())
            .push(" OR (created_at = ")
            .push_bind(at.clone())
            .push(" AND id < ")
            .push_bind(id)
            .push("))");
    }
    qb.push(" ORDER BY created_at DESC, id DESC LIMIT ")
        .push_bind(f.limit + 1);
    let mut rows = qb.build().fetch_all(&mut *conn).await?;
    let more = rows.len() as i64 > f.limit;
    rows.truncate(f.limit as usize);
    let mut names = Names::new(viewer);
    let mut items = Vec::with_capacity(rows.len());
    for row in &rows {
        let kind = Kind::parse(row.get::<String, _>("entity_type").as_str()).unwrap_or(Kind::Photo);
        let id: String = row.get("entity_id");
        let version: i64 = row.get("version");
        let previous = match version {
            1 => None,
            v => snapshot_of(&mut conn, kind, &id, v - 1)
                .await?
                .map(|s| api_snapshot(kind, &s)),
        };
        let mut it = item(&mut conn, &mut names, row, previous.as_ref()).await?;
        let current = version_count(&mut conn, kind, &id).await?;
        it["current_version"] = Value::from(current);
        it["entity_label"] = Value::from(entity_label(
            kind,
            &api_snapshot(kind, &parse(row.get("snapshot"))),
        ));
        items.push(it);
    }
    let next = if more {
        rows.last().map(|r| {
            crate::routes::util::encode_cursor(&[
                &r.get::<String, _>("created_at"),
                &r.get::<i64, _>("id").to_string(),
            ])
        })
    } else {
        None
    };
    Ok(json!({ "items": items, "next_cursor": next }))
}

pub async fn anonymise(conn: &mut SqliteConnection, user_id: &str) -> Result<(), sqlx::Error> {
    sqlx::query(
        "UPDATE content_versions SET snapshot = json_set(snapshot, '$.notes', '') WHERE entity_type = 'field_day' AND json_extract(snapshot, '$.author_id') = ?",
    )
    .bind(user_id)
    .execute(&mut *conn)
    .await?;
    sqlx::query("UPDATE content_versions SET actor_id = NULL WHERE actor_id = ?")
        .bind(user_id)
        .execute(&mut *conn)
        .await?;
    sqlx::query(
        "UPDATE content_versions SET snapshot = json_set(snapshot, '$.author_id', NULL) WHERE json_extract(snapshot, '$.author_id') = ?",
    )
    .bind(user_id)
    .execute(conn)
    .await?;
    Ok(())
}

pub async fn forget_field_day_notes(
    conn: &mut SqliteConnection,
    inactive_before: &str,
) -> Result<(), sqlx::Error> {
    sqlx::query(
        "UPDATE content_versions SET snapshot = json_set(snapshot, '$.notes', '')
         WHERE entity_type = 'field_day' AND entity_id IN
         (SELECT d.id FROM field_days d JOIN users u ON u.id = d.author_id WHERE u.last_seen_at < ?)",
    )
    .bind(inactive_before)
    .execute(conn)
    .await?;
    Ok(())
}
