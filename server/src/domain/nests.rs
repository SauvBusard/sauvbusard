use super::actor::Actor;
use super::observations::{Outcome, parse_object};
use super::project;
use super::reference::{chick_age_days, national_species_code, transition_allowed};
use super::spec::{self, Obj, row_json, upsert, validate};
use super::store;
use super::time;
use crate::app::AppState;
use crate::db;
use crate::error::{ApiError, ApiResult, FieldError};
use crate::geo;
use crate::media::sign::UrlSigner;
use axum::http::StatusCode;
use chrono::{Duration, NaiveDate};
use serde_json::{Value, json};
use sqlx::{Row, SqliteConnection};

pub const SELECT: &str =
    "SELECT n.*, CASE WHEN u.deletion_due_at IS NULL THEN u.pseudonym END AS author_pseudonym, c.contact AS farmer_contact FROM nests n
    LEFT JOIN users u ON u.id = n.author_id LEFT JOIN nest_farmer_contacts c ON c.nest_id = n.id";

pub async fn view_row(
    conn: &mut SqliteConnection,
    row: &sqlx::sqlite::SqliteRow,
    viewer: &Actor,
    grid_m: f64,
) -> Result<(Value, bool), sqlx::Error> {
    let sp = spec::nest();
    let mut m = row_json(row, &sp.fields, sp.server_cols);
    m.insert(
        "farmer_contact".into(),
        row.get::<Option<String>, _>("farmer_contact")
            .map_or(Value::Null, Value::from),
    );
    m.insert(
        "author_pseudonym".into(),
        row.get::<Option<String>, _>("author_pseudonym")
            .map_or(Value::Null, Value::from),
    );
    let id = m["id"].as_str().unwrap_or_default().to_string();
    let p = project::nest(&mut m, viewer, grid_m);
    if p.audit {
        store::audit(conn, viewer, "nest", &id).await?;
    }
    crate::moderation::shape::nest(conn, viewer, &mut m).await?;
    Ok((Value::Object(m), p.exact))
}

pub async fn detail(
    conn: &mut SqliteConnection,
    viewer: &Actor,
    mut nest: Value,
    exact: bool,
    signer: &UrlSigner,
) -> Result<Value, sqlx::Error> {
    let id = nest["id"].as_str().unwrap_or_default().to_string();
    let events = sqlx::query(
        "SELECT e.id, e.from_status, e.to_status, e.changed_at, e.note, u.pseudonym AS actor_pseudonym
         FROM nest_status_events e LEFT JOIN users u ON u.id = e.actor_id WHERE e.nest_id = ? ORDER BY e.changed_at, e.rowid",
    )
    .bind(&id)
    .fetch_all(&mut *conn)
    .await?;
    let history: Vec<Value> = events
        .iter()
        .map(|r| {
            json!({
                "id": r.get::<String, _>("id"),
                "from_status": r.get::<Option<String>, _>("from_status"),
                "to_status": r.get::<String, _>("to_status"),
                "changed_at": r.get::<String, _>("changed_at"),
                "actor_pseudonym": r.get::<Option<String>, _>("actor_pseudonym"),
                "note": r.get::<Option<String>, _>("note"),
            })
        })
        .collect();
    let o = nest.as_object_mut().expect("object");
    o.insert("status_history".into(), Value::Array(history));
    o.insert(
        "visits".into(),
        Value::Array(visits_of(conn, &id, exact).await?),
    );
    o.insert("chicks".into(), Value::Array(chicks_of(conn, &id).await?));
    o.insert(
        "photos".into(),
        Value::Array(store::photos_of(conn, "nest_id", &id).await?),
    );
    o.insert(
        "videos".into(),
        Value::Array(store::videos_of(conn, "nest_id", &id, viewer, signer).await?),
    );
    crate::moderation::shape::nest(conn, viewer, o).await?;
    Ok(nest)
}

pub fn visit_json(row: &sqlx::sqlite::SqliteRow, exact: bool) -> Value {
    let sp = spec::visit();
    let mut m = row_json(row, &sp.fields, sp.server_cols);
    if !exact {
        m.insert("notes".into(), Value::Null);
    }
    Value::Object(m)
}

pub fn chick_json(row: &sqlx::sqlite::SqliteRow) -> Value {
    let sp = spec::chick();
    Value::Object(row_json(row, &sp.fields, sp.server_cols))
}

pub async fn visits_of(
    conn: &mut SqliteConnection,
    nest_id: &str,
    exact: bool,
) -> Result<Vec<Value>, sqlx::Error> {
    let rows = sqlx::query("SELECT * FROM nest_visits WHERE nest_id = ? AND deleted_at IS NULL ORDER BY visited_at, id")
        .bind(nest_id)
        .fetch_all(conn)
        .await?;
    Ok(rows.iter().map(|r| visit_json(r, exact)).collect())
}

pub async fn chicks_of(
    conn: &mut SqliteConnection,
    nest_id: &str,
) -> Result<Vec<Value>, sqlx::Error> {
    let rows = sqlx::query("SELECT * FROM nest_chicks WHERE nest_id = ? AND deleted_at IS NULL ORDER BY created_at, id")
        .bind(nest_id)
        .fetch_all(conn)
        .await?;
    Ok(rows.iter().map(chick_json).collect())
}

pub async fn load(
    state: &AppState,
    viewer: &Actor,
    id: &str,
    with_detail: bool,
) -> ApiResult<Option<Value>> {
    let mut conn = state.pool.acquire().await?;
    let row = sqlx::query(sqlx::AssertSqlSafe(format!("{SELECT} WHERE n.id = ?")))
        .bind(id)
        .fetch_optional(&mut *conn)
        .await?;
    let Some(row) = row else { return Ok(None) };
    if row.get::<Option<String>, _>("deleted_at").is_some() {
        return Ok(None);
    }
    let (v, exact) = view_row(&mut conn, &row, viewer, state.blur_grid()).await?;
    Ok(Some(if with_detail {
        detail(&mut conn, viewer, v, exact, &state.signer).await?
    } else {
        v
    }))
}

pub async fn load_any(state: &AppState, viewer: &Actor, id: &str) -> ApiResult<Option<Value>> {
    let mut conn = state.pool.acquire().await?;
    let row = sqlx::query(sqlx::AssertSqlSafe(format!("{SELECT} WHERE n.id = ?")))
        .bind(id)
        .fetch_optional(&mut *conn)
        .await?;
    match row {
        Some(row) => Ok(Some(
            view_row(&mut conn, &row, viewer, state.blur_grid())
                .await?
                .0,
        )),
        None => Ok(None),
    }
}

enum Contact {
    Keep,
    Remove,
    Set(String),
}

fn letters(mut n: usize) -> String {
    let mut s = String::new();
    loop {
        s.insert(0, (b'A' + (n % 26) as u8) as char);
        if n < 26 {
            return s;
        }
        n = n / 26 - 1;
    }
}

async fn assign_national_code(
    conn: &mut SqliteConnection,
    year: i64,
    species: &str,
    insee: &str,
) -> Result<Option<String>, sqlx::Error> {
    let Some(code) = national_species_code(species) else {
        return Ok(None);
    };
    let prefix = format!("{:02}{}{}", year % 100, code, insee);
    let taken: Vec<String> =
        sqlx::query_scalar("SELECT national_code FROM nests WHERE national_code LIKE ?")
            .bind(format!("{prefix}%"))
            .fetch_all(conn)
            .await?;
    (0..)
        .map(|n| format!("{prefix}{}", letters(n)))
        .find(|c| !taken.contains(c))
        .map_or(Ok(None), |c| Ok(Some(c)))
}

pub async fn write(
    state: &AppState,
    actor: &Actor,
    raw: &Value,
    note: Option<String>,
) -> ApiResult<(String, Outcome)> {
    let obj = parse_object(raw)?;
    let sp = spec::nest();
    let mut errors: Vec<FieldError> = Vec::new();
    let mut vals = validate(&sp.fields, obj, &mut errors);
    let contact = match obj.get("farmer_contact") {
        None => Contact::Keep,
        Some(Value::Null) => Contact::Remove,
        Some(Value::String(s)) if s.trim().is_empty() => Contact::Remove,
        Some(Value::String(s)) if s.chars().count() <= 512 => Contact::Set(s.clone()),
        Some(Value::String(_)) => {
            errors.push(FieldError::new("farmer_contact", "at most 512 characters"));
            Contact::Keep
        }
        Some(_) => {
            errors.push(FieldError::new("farmer_contact", "must be a string"));
            Contact::Keep
        }
    };
    if !errors.is_empty() {
        return Err(ApiError::validation(errors));
    }
    for k in ["lat", "lon"] {
        let v = vals[k].as_f64().unwrap_or(0.0);
        vals.insert(k.into(), Value::from(geo::round5(v)));
    }
    let id = vals["id"].as_str().unwrap_or_default().to_string();
    let now = time::now();
    if vals["updated_at"]
        .as_str()
        .is_some_and(|u| u > time::offset_now(Duration::minutes(5)).as_str())
    {
        vals.insert("updated_at".into(), Value::String(now.clone()));
    }
    let new_status = vals["status"].as_str().unwrap_or("suspected").to_string();

    let mut tx = state.pool.begin_with("BEGIN IMMEDIATE").await?;
    let existing = sqlx::query(
        "SELECT author_id, sector_id, status, updated_at, national_code, deleted_at FROM nests WHERE id = ?",
    )
    .bind(&id)
    .fetch_optional(&mut *tx)
    .await?;
    let mut national_code: Option<String> = None;
    let mut old_status: Option<String> = None;
    let mut old_deleted: Option<String> = None;
    if let Some(row) = &existing {
        old_deleted = row.get("deleted_at");
        let author: Option<String> = row.get("author_id");
        let sector: Option<String> = row.get("sector_id");
        if !actor.can_edit(author.as_deref(), sector.as_deref()) {
            return Err(ApiError::forbidden("forbidden"));
        }
        let stored: String = row.get("updated_at");
        if vals["updated_at"].as_str().unwrap_or_default() <= stored.as_str() {
            return Ok((id, Outcome::Stale));
        }
        let from: String = row.get("status");
        if !actor.privileged_on(sector.as_deref()) && !transition_allowed(&from, &new_status) {
            return Err(
                ApiError::code(StatusCode::UNPROCESSABLE_ENTITY, "invalid_transition")
                    .detail(format!("{from} -> {new_status}")),
            );
        }
        national_code = row.get("national_code");
        old_status = Some(from);
    }
    let placement = geo::place(
        &mut tx,
        vals["lat"].as_f64().unwrap_or(0.0),
        vals["lon"].as_f64().unwrap_or(0.0),
    )
    .await?;
    if national_code.is_none()
        && let Some(insee) = vals.get("commune_insee").and_then(Value::as_str)
    {
        national_code = assign_national_code(
            &mut tx,
            vals["season_year"].as_i64().unwrap_or(0),
            vals["species"].as_str().unwrap_or("unknown"),
            insee,
        )
        .await?;
    }
    let seq = db::next_seq(&mut tx).await?;
    vals.insert("author_id".into(), Value::from(actor.id.clone()));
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
        "national_code".into(),
        national_code.map_or(Value::Null, Value::from),
    );
    upsert(&mut tx, "nests", &vals, &["id", "created_at", "author_id"]).await?;
    let updated_at = vals["updated_at"].as_str().unwrap_or_default().to_string();
    match contact {
        Contact::Keep => {}
        Contact::Remove => {
            sqlx::query("DELETE FROM nest_farmer_contacts WHERE nest_id = ?")
                .bind(&id)
                .execute(&mut *tx)
                .await?;
        }
        Contact::Set(c) => {
            sqlx::query(
                "INSERT INTO nest_farmer_contacts (nest_id, contact, updated_at) VALUES (?, ?, ?)
                 ON CONFLICT(nest_id) DO UPDATE SET contact = excluded.contact, updated_at = excluded.updated_at",
            )
            .bind(&id)
            .bind(c)
            .bind(&updated_at)
            .execute(&mut *tx)
            .await?;
        }
    }
    if old_status.as_deref() != Some(new_status.as_str()) {
        sqlx::query(
            "INSERT INTO nest_status_events (id, nest_id, from_status, to_status, changed_at, actor_id, note) VALUES (?, ?, ?, ?, ?, ?, ?)",
        )
        .bind(uuid::Uuid::now_v7().to_string())
        .bind(&id)
        .bind(&old_status)
        .bind(&new_status)
        .bind(&now)
        .bind(&actor.id)
        .bind(&note)
        .execute(&mut *tx)
        .await?;
    }
    if let Some(stamp) = vals.get("deleted_at").and_then(Value::as_str) {
        cascade_delete(&mut tx, &id, stamp).await?;
    } else if let Some(stamp) = &old_deleted {
        crate::trash::restore_children(&mut tx, &id, stamp, &updated_at).await?;
    }
    tx.commit().await?;
    Ok((id, Outcome::Applied))
}

pub async fn cascade_delete(
    conn: &mut SqliteConnection,
    nest_id: &str,
    at: &str,
) -> Result<(), sqlx::Error> {
    for table in ["nest_visits", "nest_chicks"] {
        let ids: Vec<String> = sqlx::query_scalar(sqlx::AssertSqlSafe(format!(
            "SELECT id FROM {table} WHERE nest_id = ? AND deleted_at IS NULL"
        )))
        .bind(nest_id)
        .fetch_all(&mut *conn)
        .await?;
        for cid in ids {
            let seq = db::next_seq(conn).await?;
            sqlx::query(sqlx::AssertSqlSafe(format!(
                "UPDATE {table} SET deleted_at = ?1, updated_at = ?1, seq = ?2 WHERE id = ?3"
            )))
            .bind(at)
            .bind(seq)
            .bind(cid)
            .execute(&mut *conn)
            .await?;
        }
    }
    Ok(())
}

pub async fn content_deleted(
    conn: &mut SqliteConnection,
    actor: &Actor,
    target_type: &str,
    id: &str,
    author_id: Option<&str>,
    at: &str,
) -> Result<(), sqlx::Error> {
    crate::auth::accounts::admin_event(
        conn,
        (&actor.id, &actor.pseudonym),
        "content_deleted",
        (target_type, id),
        &json!({ "author_id": author_id }),
        at,
    )
    .await
}

pub async fn soft_delete(state: &AppState, actor: &Actor, id: &str) -> ApiResult<()> {
    let mut tx = state.pool.begin_with("BEGIN IMMEDIATE").await?;
    let row = sqlx::query("SELECT author_id, sector_id, deleted_at FROM nests WHERE id = ?")
        .bind(id)
        .fetch_optional(&mut *tx)
        .await?;
    let Some(row) = row else {
        return Err(ApiError::not_found());
    };
    let author = row.get::<Option<String>, _>("author_id");
    if !actor.can_edit(
        author.as_deref(),
        row.get::<Option<String>, _>("sector_id").as_deref(),
    ) {
        return Err(ApiError::forbidden("forbidden"));
    }
    let foreign_admin = actor.guard_foreign_admin(author.as_deref())?;
    if row.get::<Option<String>, _>("deleted_at").is_some() {
        return Ok(());
    }
    let now = state.clock.stamp();
    if foreign_admin {
        content_deleted(&mut tx, actor, "nest", id, author.as_deref(), &now).await?;
    }
    let seq = db::next_seq(&mut tx).await?;
    sqlx::query("UPDATE nests SET deleted_at = ?1, updated_at = ?1, seq = ?2 WHERE id = ?3")
        .bind(&now)
        .bind(seq)
        .bind(id)
        .execute(&mut *tx)
        .await?;
    cascade_delete(&mut tx, id, &now).await?;
    tx.commit().await?;
    crate::stats::clear_cache();
    Ok(())
}

pub async fn transition(
    state: &AppState,
    actor: &Actor,
    id: &str,
    to: &str,
    note: Option<String>,
) -> ApiResult<()> {
    let row = {
        let mut conn = state.pool.acquire().await?;
        sqlx::query("SELECT * FROM nests WHERE id = ?")
            .bind(id)
            .fetch_optional(&mut *conn)
            .await?
    };
    let Some(row) = row else {
        return Err(ApiError::not_found());
    };
    if row.get::<Option<String>, _>("deleted_at").is_some() {
        return Err(ApiError::not_found());
    }
    let sp = spec::nest();
    let mut m = row_json(&row, &sp.fields, sp.server_cols);
    let stored: String = row.get("updated_at");
    let now = time::now();
    m.insert("status".into(), Value::from(to));
    m.insert(
        "updated_at".into(),
        Value::from(if now > stored {
            now
        } else {
            time::bump(&stored)
        }),
    );
    let (_, outcome) = write(state, actor, &Value::Object(m), note).await?;
    match outcome {
        Outcome::Applied => Ok(()),
        Outcome::Stale => Err(ApiError::conflict("stale")),
    }
}

#[derive(Clone, Copy, PartialEq, Eq)]
pub enum Child {
    Visit,
    Chick,
}

impl Child {
    pub fn spec(self) -> &'static spec::Spec {
        match self {
            Child::Visit => spec::visit(),
            Child::Chick => spec::chick(),
        }
    }
}

pub async fn write_child(
    state: &AppState,
    actor: &Actor,
    kind: Child,
    raw: &Value,
) -> ApiResult<(String, Outcome)> {
    let obj = parse_object(raw)?;
    let sp = kind.spec();
    let mut errors: Vec<FieldError> = Vec::new();
    let mut vals: Obj = validate(&sp.fields, obj, &mut errors);
    if !errors.is_empty() {
        return Err(ApiError::validation(errors));
    }
    let id = vals["id"].as_str().unwrap_or_default().to_string();
    let nest_id = vals["nest_id"].as_str().unwrap_or_default().to_string();
    if vals["updated_at"]
        .as_str()
        .is_some_and(|u| u > time::offset_now(Duration::minutes(5)).as_str())
    {
        vals.insert("updated_at".into(), Value::String(time::now()));
    }
    let mut tx = state.pool.begin_with("BEGIN IMMEDIATE").await?;
    let parent = sqlx::query("SELECT author_id, sector_id, species FROM nests WHERE id = ?")
        .bind(&nest_id)
        .fetch_optional(&mut *tx)
        .await?;
    let Some(parent) = parent else {
        return Err(ApiError::invalid("nest_id", "unknown nest"));
    };
    let p_author: Option<String> = parent.get("author_id");
    let p_sector: Option<String> = parent.get("sector_id");
    let existing = sqlx::query(sqlx::AssertSqlSafe(format!(
        "SELECT author_id, nest_id, updated_at FROM {} WHERE id = ?",
        sp.table
    )))
    .bind(&id)
    .fetch_optional(&mut *tx)
    .await?;
    if let Some(row) = &existing {
        if row.get::<String, _>("nest_id") != nest_id {
            return Err(ApiError::invalid("nest_id", "cannot be changed"));
        }
        let author: Option<String> = row.get("author_id");
        if !actor.is_author(author.as_deref()) && !actor.privileged_on(p_sector.as_deref()) {
            return Err(ApiError::forbidden("forbidden"));
        }
        let stored: String = row.get("updated_at");
        if vals["updated_at"].as_str().unwrap_or_default() <= stored.as_str() {
            return Ok((id, Outcome::Stale));
        }
    } else if !actor.can_edit(p_author.as_deref(), p_sector.as_deref()) {
        return Err(ApiError::forbidden("forbidden"));
    }
    if kind == Child::Chick {
        let species: String = parent.get("species");
        let age = vals
            .get("wing_mm")
            .and_then(Value::as_i64)
            .and_then(|w| chick_age_days(&species, w));
        let birth = match (age, vals.get("ringed_on").and_then(Value::as_str)) {
            (Some(a), Some(d)) => NaiveDate::parse_from_str(d, "%Y-%m-%d")
                .ok()
                .map(|d| (d - Duration::days(a)).format("%Y-%m-%d").to_string()),
            _ => None,
        };
        let age = if birth.is_some() { age } else { None };
        vals.insert("age_days".into(), age.map_or(Value::Null, Value::from));
        vals.insert("birth_on".into(), birth.map_or(Value::Null, Value::from));
    }
    let seq = db::next_seq(&mut tx).await?;
    vals.insert("author_id".into(), Value::from(actor.id.clone()));
    vals.insert("seq".into(), Value::from(seq));
    upsert(&mut tx, sp.table, &vals, &["id", "created_at", "author_id"]).await?;
    tx.commit().await?;
    Ok((id, Outcome::Applied))
}

pub async fn load_child(
    state: &AppState,
    viewer: &Actor,
    kind: Child,
    id: &str,
    include_deleted: bool,
) -> ApiResult<Option<Value>> {
    let mut conn = state.pool.acquire().await?;
    let sp = kind.spec();
    let row = sqlx::query(sqlx::AssertSqlSafe(format!(
        "SELECT * FROM {} WHERE id = ?",
        sp.table
    )))
    .bind(id)
    .fetch_optional(&mut *conn)
    .await?;
    let Some(row) = row else { return Ok(None) };
    if !include_deleted && row.get::<Option<String>, _>("deleted_at").is_some() {
        return Ok(None);
    }
    Ok(Some(match kind {
        Child::Chick => chick_json(&row),
        Child::Visit => {
            let nest = load_any(state, viewer, row.get::<String, _>("nest_id").as_str()).await?;
            let exact = nest.is_some_and(|n| n["location_precision"] == "exact");
            visit_json(&row, exact)
        }
    }))
}

pub async fn soft_delete_child(
    state: &AppState,
    actor: &Actor,
    kind: Child,
    id: &str,
) -> ApiResult<()> {
    let sp = kind.spec();
    let mut tx = state.pool.begin_with("BEGIN IMMEDIATE").await?;
    let row = sqlx::query(sqlx::AssertSqlSafe(format!(
        "SELECT c.author_id, c.deleted_at, n.sector_id FROM {} c JOIN nests n ON n.id = c.nest_id WHERE c.id = ?",
        sp.table
    )))
    .bind(id)
    .fetch_optional(&mut *tx)
    .await?;
    let Some(row) = row else {
        return Err(ApiError::not_found());
    };
    let author = row.get::<Option<String>, _>("author_id");
    if !actor.is_author(author.as_deref())
        && !actor.privileged_on(row.get::<Option<String>, _>("sector_id").as_deref())
    {
        return Err(ApiError::forbidden("forbidden"));
    }
    let foreign_admin = actor.guard_foreign_admin(author.as_deref())?;
    if row.get::<Option<String>, _>("deleted_at").is_some() {
        return Ok(());
    }
    let now = state.clock.stamp();
    if foreign_admin {
        let kind = if kind == Child::Visit {
            "nest_visit"
        } else {
            "nest_chick"
        };
        content_deleted(&mut tx, actor, kind, id, author.as_deref(), &now).await?;
    }
    let seq = db::next_seq(&mut tx).await?;
    sqlx::query(sqlx::AssertSqlSafe(format!(
        "UPDATE {} SET deleted_at = ?1, updated_at = ?1, seq = ?2 WHERE id = ?3",
        sp.table
    )))
    .bind(&now)
    .bind(seq)
    .bind(id)
    .execute(&mut *tx)
    .await?;
    tx.commit().await?;
    crate::stats::clear_cache();
    Ok(())
}

pub struct ListFilter {
    pub bbox: Option<(f64, f64, f64, f64)>,
    pub species: Vec<String>,
    pub statuses: Vec<String>,
    pub year: Option<i64>,
    pub sector_id: Option<String>,
    pub mine: bool,
    pub limit: i64,
    pub cursor: Option<(String, String)>,
}

pub async fn list(
    state: &AppState,
    viewer: &Actor,
    f: ListFilter,
) -> ApiResult<(Vec<Value>, Option<(String, String)>)> {
    let mut qb =
        sqlx::QueryBuilder::<sqlx::Sqlite>::new(format!("{SELECT} WHERE n.deleted_at IS NULL"));
    if let Some((a, b, c, d)) = f.bbox {
        qb.push(" AND n.lon >= ")
            .push_bind(a)
            .push(" AND n.lat >= ")
            .push_bind(b);
        qb.push(" AND n.lon <= ")
            .push_bind(c)
            .push(" AND n.lat <= ")
            .push_bind(d);
    }
    for (col, list) in [("species", &f.species), ("status", &f.statuses)] {
        if !list.is_empty() {
            qb.push(format!(" AND n.{col} IN ("));
            let mut sep = qb.separated(", ");
            for s in list {
                sep.push_bind(s.clone());
            }
            qb.push(")");
        }
    }
    if let Some(y) = f.year {
        qb.push(" AND n.season_year = ").push_bind(y);
    }
    if let Some(s) = &f.sector_id {
        qb.push(" AND n.sector_id = ").push_bind(s.clone());
    }
    if f.mine {
        qb.push(" AND n.author_id = ").push_bind(viewer.id.clone());
    }
    if let Some((at, id)) = &f.cursor {
        qb.push(" AND (n.updated_at, n.id) < (")
            .push_bind(at.clone())
            .push(", ")
            .push_bind(id.clone())
            .push(")");
    }
    qb.push(" ORDER BY n.updated_at DESC, n.id DESC LIMIT ")
        .push_bind(f.limit + 1);
    let mut conn = state.pool.acquire().await?;
    let rows = qb.build().fetch_all(&mut *conn).await?;
    let more = rows.len() as i64 > f.limit;
    let mut items = Vec::new();
    let mut last = None;
    for row in rows.iter().take(f.limit as usize) {
        items.push(view_row(&mut conn, row, viewer, state.blur_grid()).await?.0);
        last = Some((
            row.get::<String, _>("updated_at"),
            row.get::<String, _>("id"),
        ));
    }
    Ok((items, if more { last } else { None }))
}
