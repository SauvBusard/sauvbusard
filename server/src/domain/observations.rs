use super::actor::Actor;
use super::lookups::{Lookups, Parent};
use super::project;
use super::reference::{round3, wilson};
use super::spec::{self, Obj, row_json, upsert, validate};
use super::time;
use crate::app::AppState;
use crate::db;
use crate::error::{ApiError, ApiResult, FieldError};
use crate::geo;
use crate::media::sign::UrlSigner;
use chrono::Duration;
use serde_json::{Value, json};
use sqlx::{Row, SqliteConnection};

macro_rules! columns {
    () => {
        "SELECT o.*, CASE WHEN u.deletion_due_at IS NULL THEN u.pseudonym END AS author_pseudonym"
    };
}

macro_rules! from {
    () => {
        " FROM observations o LEFT JOIN users u ON u.id = o.author_id"
    };
}

pub const COLUMNS: &str = columns!();
pub const FROM: &str = from!();
pub const SELECT: &str = concat!(columns!(), from!());

pub enum Outcome {
    Applied,
    Stale,
}

#[derive(Clone, Debug)]
pub enum Precondition {
    Any,
    Version(String),
}

impl Precondition {
    pub fn parse(raw: &str) -> Option<Precondition> {
        let t = raw.trim();
        if t == "*" {
            return Some(Precondition::Any);
        }
        let t = t.strip_prefix("W/").unwrap_or(t);
        let t = t.trim_matches('"');
        time::parse(t).map(|d| Precondition::Version(time::fmt(d)))
    }

    pub fn matches(&self, stored: &str) -> bool {
        match self {
            Precondition::Any => true,
            Precondition::Version(v) => v == stored,
        }
    }
}

pub fn next_version(stored: &str) -> String {
    std::cmp::max(time::now(), time::bump(stored))
}

pub fn with_current_stamp(obj: &Obj) -> Obj {
    let mut owned = obj.clone();
    owned.insert("updated_at".into(), Value::String(time::now()));
    owned
}

pub async fn view_row(
    conn: &mut SqliteConnection,
    row: &sqlx::sqlite::SqliteRow,
    viewer: &Actor,
    with_duplicates: bool,
    lk: &Lookups,
) -> Result<Value, sqlx::Error> {
    let sp = spec::observation();
    let mut m = row_json(row, &sp.fields, sp.server_cols);
    m.insert(
        "author_pseudonym".into(),
        row.get::<Option<String>, _>("author_pseudonym")
            .map_or(Value::Null, Value::from),
    );
    let id = m["id"].as_str().unwrap_or_default().to_string();
    project::observation(&mut m);
    m.insert("photos".into(), Value::Array(lk.photos(&id)));
    m.insert("videos".into(), Value::Array(lk.videos(&id)));
    let (up, down) = lk.votes(&id);
    m.insert("votes_up".into(), up.into());
    m.insert("votes_down".into(), down.into());
    m.insert("score".into(), round3(wilson(up, down)).into());
    m.insert(
        "my_vote".into(),
        lk.my_vote(&id).map_or(Value::Null, Value::from),
    );
    crate::moderation::shape::observation(lk, viewer, &mut m);
    if with_duplicates {
        let ids = duplicates(conn, &id, &m_exact_coords(row)).await?;
        m.insert("possible_duplicate_ids".into(), json!(ids));
    }
    Ok(Value::Object(m))
}

pub async fn view_rows(
    conn: &mut SqliteConnection,
    rows: &[sqlx::sqlite::SqliteRow],
    viewer: &Actor,
    with_duplicates: bool,
    signer: &UrlSigner,
) -> Result<Vec<Value>, sqlx::Error> {
    let ids: Vec<String> = rows.iter().map(|r| r.get("id")).collect();
    let lk = Lookups::load(conn, viewer, signer, Parent::Observation, &ids).await?;
    let mut out = Vec::with_capacity(rows.len());
    for row in rows {
        out.push(view_row(conn, row, viewer, with_duplicates, &lk).await?);
    }
    Ok(out)
}

fn m_exact_coords(row: &sqlx::sqlite::SqliteRow) -> (f64, f64, String, String) {
    (
        row.get("lat"),
        row.get("lon"),
        row.get("species"),
        row.get("observed_at"),
    )
}

async fn duplicates(
    conn: &mut SqliteConnection,
    id: &str,
    (lat, lon, species, observed_at): &(f64, f64, String, String),
) -> Result<Vec<String>, sqlx::Error> {
    let dlat = 0.0046;
    let dlon = dlat / lat.to_radians().cos().max(0.01);
    let rows = sqlx::query(
        "SELECT id, lat, lon FROM observations WHERE id != ? AND deleted_at IS NULL AND species = ?
         AND lat BETWEEN ? AND ? AND lon BETWEEN ? AND ?
         AND abs(julianday(observed_at) - julianday(?)) <= 0.08334 ORDER BY observed_at, id",
    )
    .bind(id)
    .bind(species)
    .bind(lat - dlat)
    .bind(lat + dlat)
    .bind(lon - dlon)
    .bind(lon + dlon)
    .bind(observed_at)
    .fetch_all(conn)
    .await?;
    Ok(rows
        .iter()
        .filter(|r| geo::haversine_m(*lat, *lon, r.get("lat"), r.get("lon")) < 500.0)
        .map(|r| r.get::<String, _>("id"))
        .collect())
}

pub async fn load(
    state: &AppState,
    viewer: &Actor,
    id: &str,
    with_duplicates: bool,
    include_deleted: bool,
) -> ApiResult<Option<Value>> {
    let mut conn = state.pool.acquire().await?;
    let row = sqlx::query(sqlx::AssertSqlSafe(format!("{SELECT} WHERE o.id = ?")))
        .bind(id)
        .fetch_optional(&mut *conn)
        .await?;
    let Some(row) = row else { return Ok(None) };
    if !include_deleted && row.get::<Option<String>, _>("deleted_at").is_some() {
        return Ok(None);
    }
    Ok(view_rows(
        &mut conn,
        std::slice::from_ref(&row),
        viewer,
        with_duplicates,
        &state.signer,
    )
    .await?
    .pop())
}

pub fn parse_object(raw: &Value) -> ApiResult<&Obj> {
    raw.as_object()
        .ok_or_else(|| ApiError::invalid("body", "must be a JSON object"))
}

pub async fn write(state: &AppState, actor: &Actor, raw: &Value) -> ApiResult<(String, Outcome)> {
    write_with(state, actor, raw, None).await
}

pub async fn write_with(
    state: &AppState,
    actor: &Actor,
    raw: &Value,
    pre: Option<&Precondition>,
) -> ApiResult<(String, Outcome)> {
    let parsed = parse_object(raw)?;
    let stamped;
    let obj = if pre.is_some() {
        stamped = with_current_stamp(parsed);
        &stamped
    } else {
        parsed
    };
    let sp = spec::observation();
    let mut errors: Vec<FieldError> = Vec::new();
    let mut vals = validate(&sp.fields, obj, &mut errors);
    if let Some(at) = vals.get("observed_at").and_then(Value::as_str)
        && at > time::offset_now(Duration::minutes(5)).as_str()
    {
        errors.push(FieldError::new("observed_at", "must not be in the future"));
    }
    if !errors.is_empty() {
        return Err(ApiError::validation(errors));
    }
    if vals.get("tag_status").and_then(Value::as_str) != Some("read") {
        vals.insert("wing_tag_code".into(), Value::Null);
        vals.insert("ring_number".into(), Value::Null);
    }
    for k in ["lat", "lon"] {
        let v = vals[k].as_f64().unwrap_or(0.0);
        vals.insert(k.into(), Value::from(geo::round5(v)));
    }
    let id = vals["id"].as_str().unwrap_or_default().to_string();
    let now = time::now();
    let max_updated = time::offset_now(Duration::minutes(5));
    if vals["updated_at"]
        .as_str()
        .is_some_and(|u| u > max_updated.as_str())
    {
        vals.insert("updated_at".into(), Value::String(now.clone()));
    }

    let mut tx = state.pool.begin_with("BEGIN IMMEDIATE").await?;
    crate::history::begin_as(&mut tx, actor, &state.clock.stamp()).await?;
    if let Some(nest_id) = vals.get("nest_id").and_then(Value::as_str) {
        let n: i64 = sqlx::query_scalar("SELECT COUNT(*) FROM nests WHERE id = ?")
            .bind(nest_id)
            .fetch_one(&mut *tx)
            .await?;
        if n == 0 {
            return Err(ApiError::invalid("nest_id", "unknown nest"));
        }
    }
    let existing = sqlx::query(
        "SELECT author_id, updated_at, created_at, deleted_at, departement_code FROM observations WHERE id = ?",
    )
    .bind(&id)
    .fetch_optional(&mut *tx)
    .await?;
    let mut foreign_admin = None;
    if let Some(row) = &existing {
        let author: Option<String> = row.get("author_id");
        if actor.guard_any_content(author.as_deref())? {
            foreign_admin = Some(author.clone());
        } else if !actor.is_author(author.as_deref()) {
            return Err(ApiError::forbidden("forbidden"));
        }
        keep_moderated_trash(&mut tx, actor, "observation", &id, row, &mut vals).await?;
        let stored: String = row.get("updated_at");
        match pre {
            Some(p) if !p.matches(&stored) => return Ok((id, Outcome::Stale)),
            Some(_) => {
                vals.insert("updated_at".into(), Value::String(next_version(&stored)));
            }
            None if vals["updated_at"].as_str().unwrap_or_default() <= stored.as_str() => {
                return Ok((id, Outcome::Stale));
            }
            None => {}
        }
    }
    own_trash_stamp(
        state,
        existing
            .as_ref()
            .and_then(|r| r.get::<Option<String>, _>("deleted_at"))
            .as_deref(),
        &mut vals,
    );
    let placement = geo::place(
        &mut tx,
        vals["lat"].as_f64().unwrap_or(0.0),
        vals["lon"].as_f64().unwrap_or(0.0),
    )
    .await?;
    let previous = existing
        .as_ref()
        .map(|r| r.get::<Option<String>, _>("departement_code"));
    super::territory::guard(
        &mut tx,
        placement.departement_code.as_deref(),
        previous.as_ref().map(|p| p.as_deref()),
    )
    .await?;
    let seq = db::next_seq(&mut tx).await?;
    vals.insert("author_id".into(), Value::from(actor.id.clone()));
    vals.insert("updated_by".into(), Value::from(actor.id.clone()));
    vals.insert("seq".into(), Value::from(seq));
    vals.insert(
        "region_code".into(),
        placement.region_code.map_or(Value::Null, Value::from),
    );
    vals.insert(
        "departement_code".into(),
        placement.departement_code.map_or(Value::Null, Value::from),
    );
    vals.insert(
        "sector_id".into(),
        placement.sector_id.map_or(Value::Null, Value::from),
    );
    vals.insert(
        "melanistic".into(),
        Value::from(vals["melanistic"].as_bool().unwrap_or(false) as i64),
    );
    upsert(
        &mut tx,
        "observations",
        &vals,
        &["id", "created_at", "author_id"],
    )
    .await?;
    if let Some(author) = &foreign_admin {
        crate::domain::nests::content_event(
            &mut tx,
            actor,
            "content_updated",
            ("observation", &id),
            author.as_deref(),
            &state.clock.stamp(),
        )
        .await?;
    }
    crate::history::commit(tx).await?;
    Ok((id, Outcome::Applied))
}

pub fn own_trash_stamp(state: &AppState, stored: Option<&str>, vals: &mut spec::Obj) {
    if vals.get("deleted_at").is_some_and(|v| !v.is_null()) {
        let stamp = stored.map_or_else(|| state.clock.stamp(), str::to_string);
        vals.insert("deleted_at".into(), Value::String(stamp));
    }
}

pub async fn keep_moderated_trash(
    conn: &mut SqliteConnection,
    actor: &Actor,
    kind: &str,
    id: &str,
    row: &sqlx::sqlite::SqliteRow,
    vals: &mut spec::Obj,
) -> Result<(), sqlx::Error> {
    let Some(at) = row.get::<Option<String>, _>("deleted_at") else {
        return Ok(());
    };
    if vals.get("deleted_at").is_none_or(Value::is_null)
        && !actor.is_admin()
        && crate::trash::moderated(conn, kind, id, &at).await?
    {
        vals.insert("deleted_at".into(), Value::String(at));
    }
    Ok(())
}

pub async fn soft_delete(state: &AppState, actor: &Actor, id: &str) -> ApiResult<()> {
    let mut tx = state.pool.begin_with("BEGIN IMMEDIATE").await?;
    crate::history::begin_as(&mut tx, actor, &state.clock.stamp()).await?;
    let row = sqlx::query("SELECT author_id, deleted_at FROM observations WHERE id = ?")
        .bind(id)
        .fetch_optional(&mut *tx)
        .await?;
    let Some(row) = row else {
        return Err(ApiError::not_found());
    };
    let author = row.get::<Option<String>, _>("author_id");
    let foreign_admin = actor.guard_any_content(author.as_deref())?;
    if !foreign_admin && !actor.is_author(author.as_deref()) {
        return Err(ApiError::forbidden("forbidden"));
    }
    if row.get::<Option<String>, _>("deleted_at").is_some() {
        return Ok(());
    }
    let now = state.clock.stamp();
    if foreign_admin {
        crate::domain::nests::content_deleted(
            &mut tx,
            actor,
            "observation",
            id,
            author.as_deref(),
            &now,
        )
        .await?;
    }
    let seq = db::next_seq(&mut tx).await?;
    sqlx::query(
        "UPDATE observations SET deleted_at = ?1, updated_at = ?1, seq = ?2, updated_by = ?4 WHERE id = ?3",
    )
    .bind(&now)
    .bind(seq)
    .bind(id)
    .bind(&actor.id)
        .execute(&mut *tx)
        .await?;
    crate::history::commit(tx).await?;
    crate::stats::clear_cache();
    Ok(())
}
