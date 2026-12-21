use super::actor::Actor;
use super::project;
use super::reference::{round3, wilson};
use super::spec::{self, Obj, row_json, upsert, validate};
use super::store;
use super::time;
use crate::app::AppState;
use crate::db;
use crate::error::{ApiError, ApiResult, FieldError};
use crate::geo;
use crate::media::sign::UrlSigner;
use chrono::Duration;
use serde_json::{Value, json};
use sqlx::{Row, SqliteConnection};

pub const SELECT: &str = "SELECT o.*, CASE WHEN u.deletion_due_at IS NULL THEN u.pseudonym END AS author_pseudonym FROM observations o LEFT JOIN users u ON u.id = o.author_id";

pub enum Outcome {
    Applied,
    Stale,
}

pub async fn view_row(
    conn: &mut SqliteConnection,
    row: &sqlx::sqlite::SqliteRow,
    viewer: &Actor,
    grid_m: f64,
    with_duplicates: bool,
    signer: &UrlSigner,
) -> Result<Value, sqlx::Error> {
    let sp = spec::observation();
    let mut m = row_json(row, &sp.fields, sp.server_cols);
    m.insert(
        "author_pseudonym".into(),
        row.get::<Option<String>, _>("author_pseudonym")
            .map_or(Value::Null, Value::from),
    );
    let id = m["id"].as_str().unwrap_or_default().to_string();
    let p = project::observation(&mut m, viewer, grid_m);
    if p.audit {
        store::audit(conn, viewer, "observation", &id).await?;
    }
    m.insert(
        "photos".into(),
        Value::Array(store::photos_of(conn, "observation_id", &id).await?),
    );
    m.insert(
        "videos".into(),
        Value::Array(store::videos_of(conn, "observation_id", &id, viewer, signer).await?),
    );
    let (up, down) = store::counted_votes(conn, &id).await?;
    m.insert("votes_up".into(), up.into());
    m.insert("votes_down".into(), down.into());
    m.insert("score".into(), round3(wilson(up, down)).into());
    m.insert(
        "my_vote".into(),
        store::my_vote(conn, &id, &viewer.id)
            .await?
            .map_or(Value::Null, Value::from),
    );
    crate::moderation::shape::observation(conn, viewer, &mut m).await?;
    if with_duplicates {
        let ids = duplicates(conn, &id, &m_exact_coords(row)).await?;
        m.insert("possible_duplicate_ids".into(), json!(ids));
    }
    Ok(Value::Object(m))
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
    Ok(Some(
        view_row(
            &mut conn,
            &row,
            viewer,
            state.blur_grid(),
            with_duplicates,
            &state.signer,
        )
        .await?,
    ))
}

pub fn parse_object(raw: &Value) -> ApiResult<&Obj> {
    raw.as_object()
        .ok_or_else(|| ApiError::invalid("body", "must be a JSON object"))
}

pub async fn write(state: &AppState, actor: &Actor, raw: &Value) -> ApiResult<(String, Outcome)> {
    let obj = parse_object(raw)?;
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
    if let Some(nest_id) = vals.get("nest_id").and_then(Value::as_str) {
        let n: i64 = sqlx::query_scalar("SELECT COUNT(*) FROM nests WHERE id = ?")
            .bind(nest_id)
            .fetch_one(&mut *tx)
            .await?;
        if n == 0 {
            return Err(ApiError::invalid("nest_id", "unknown nest"));
        }
    }
    let existing =
        sqlx::query("SELECT author_id, updated_at, created_at FROM observations WHERE id = ?")
            .bind(&id)
            .fetch_optional(&mut *tx)
            .await?;
    if let Some(row) = &existing {
        let author: Option<String> = row.get("author_id");
        if !actor.is_author(author.as_deref()) {
            return Err(ApiError::forbidden("forbidden"));
        }
        let stored: String = row.get("updated_at");
        if vals["updated_at"].as_str().unwrap_or_default() <= stored.as_str() {
            return Ok((id, Outcome::Stale));
        }
    }
    let placement = geo::place(
        &mut tx,
        vals["lat"].as_f64().unwrap_or(0.0),
        vals["lon"].as_f64().unwrap_or(0.0),
    )
    .await?;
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
    tx.commit().await?;
    Ok((id, Outcome::Applied))
}

pub async fn soft_delete(state: &AppState, actor: &Actor, id: &str) -> ApiResult<()> {
    let mut tx = state.pool.begin_with("BEGIN IMMEDIATE").await?;
    let row = sqlx::query("SELECT author_id, deleted_at FROM observations WHERE id = ?")
        .bind(id)
        .fetch_optional(&mut *tx)
        .await?;
    let Some(row) = row else {
        return Err(ApiError::not_found());
    };
    if !actor.is_author(row.get::<Option<String>, _>("author_id").as_deref()) {
        return Err(ApiError::forbidden("forbidden"));
    }
    if row.get::<Option<String>, _>("deleted_at").is_some() {
        return Ok(());
    }
    let now = state.clock.stamp();
    let seq = db::next_seq(&mut tx).await?;
    sqlx::query("UPDATE observations SET deleted_at = ?1, updated_at = ?1, seq = ?2 WHERE id = ?3")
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
    pub from: Option<String>,
    pub to: Option<String>,
    pub breeding_min: Option<i64>,
    pub author_id: Option<String>,
    pub sector_id: Option<String>,
    pub limit: i64,
    pub cursor: Option<(String, String)>,
}

pub async fn list(
    state: &AppState,
    viewer: &Actor,
    f: ListFilter,
) -> ApiResult<(Vec<Value>, Option<(String, String)>)> {
    let mut qb =
        sqlx::QueryBuilder::<sqlx::Sqlite>::new(format!("{SELECT} WHERE o.deleted_at IS NULL"));
    if let Some((a, b, c, d)) = f.bbox {
        qb.push(" AND o.lon >= ")
            .push_bind(a)
            .push(" AND o.lat >= ")
            .push_bind(b);
        qb.push(" AND o.lon <= ")
            .push_bind(c)
            .push(" AND o.lat <= ")
            .push_bind(d);
    }
    if !f.species.is_empty() {
        qb.push(" AND o.species IN (");
        let mut sep = qb.separated(", ");
        for s in &f.species {
            sep.push_bind(s.clone());
        }
        qb.push(")");
    }
    if let Some(v) = &f.from {
        qb.push(" AND o.observed_at >= ").push_bind(v.clone());
    }
    if let Some(v) = &f.to {
        qb.push(" AND o.observed_at < ").push_bind(v.clone());
    }
    if let Some(v) = f.breeding_min {
        qb.push(" AND o.breeding_index >= ").push_bind(v);
    }
    if let Some(v) = &f.author_id {
        qb.push(" AND o.author_id = ").push_bind(v.clone());
    }
    if let Some(v) = &f.sector_id {
        qb.push(" AND o.sector_id = ").push_bind(v.clone());
    }
    if let Some((at, id)) = &f.cursor {
        qb.push(" AND (o.observed_at, o.id) < (")
            .push_bind(at.clone())
            .push(", ")
            .push_bind(id.clone())
            .push(")");
    }
    qb.push(" ORDER BY o.observed_at DESC, o.id DESC LIMIT ")
        .push_bind(f.limit + 1);
    let mut conn = state.pool.acquire().await?;
    let rows = qb.build().fetch_all(&mut *conn).await?;
    let more = rows.len() as i64 > f.limit;
    let mut items = Vec::new();
    let mut last = None;
    for row in rows.iter().take(f.limit as usize) {
        items.push(
            view_row(
                &mut conn,
                row,
                viewer,
                state.blur_grid(),
                false,
                &state.signer,
            )
            .await?,
        );
        last = Some((
            row.get::<String, _>("observed_at"),
            row.get::<String, _>("id"),
        ));
    }
    Ok((items, if more { last } else { None }))
}
