use super::actor::Actor;
use super::observations::{
    Outcome, Precondition, keep_moderated_trash, next_version, own_trash_stamp, parse_object,
    with_current_stamp,
};
use super::spec::{self, row_json, upsert, validate};
use super::time;
use crate::app::AppState;
use crate::db;
use crate::error::{ApiError, ApiResult, FieldError};
use chrono::{DateTime, Duration, NaiveDate};
use serde_json::{Value, json};
use sqlx::{Row, SqliteConnection};

pub const LIST_MAX: i64 = 2000;

macro_rules! columns {
    () => {
        "SELECT f.*, CASE WHEN u.deletion_due_at IS NULL THEN u.pseudonym END AS author_pseudonym, s.name AS sector_name"
    };
}

macro_rules! from {
    () => {
        " FROM field_days f LEFT JOIN users u ON u.id = f.author_id LEFT JOIN sectors s ON s.id = f.sector_id"
    };
}

pub const SELECT: &str = concat!(columns!(), from!());

pub fn counted_km(mode: &str, km: i64) -> i64 {
    if mode == "carpool_passenger" { 0 } else { km }
}

pub fn view_json(row: &sqlx::sqlite::SqliteRow) -> Value {
    let sp = spec::field_day();
    let mut m = row_json(row, &sp.fields, sp.server_cols);
    m.insert("staff".into(), Value::Bool(row.get::<i64, _>("staff") != 0));
    m.insert(
        "updated_by".into(),
        row.get::<Option<String>, _>("updated_by")
            .map_or(Value::Null, Value::from),
    );
    m.insert(
        "author_pseudonym".into(),
        row.get::<Option<String>, _>("author_pseudonym")
            .map_or(Value::Null, Value::from),
    );
    m.insert(
        "counted_km".into(),
        counted_km(&row.get::<String, _>("mode"), row.get("km")).into(),
    );
    Value::Object(m)
}

pub fn visible_to(actor: &Actor, author: Option<&str>, sector: Option<&str>) -> bool {
    actor.can_edit(author, sector)
}

pub fn guard_visible(
    actor: &Actor,
    author: Option<&str>,
    sector: Option<&str>,
) -> Result<(), ApiError> {
    if visible_to(actor, author, sector) {
        Ok(())
    } else if actor.edits_any_content() {
        Err(ApiError::forbidden("mfa_enrolment_required"))
    } else {
        Err(ApiError::not_found())
    }
}

pub async fn load_any(
    conn: &mut SqliteConnection,
    id: &str,
) -> Result<Option<sqlx::sqlite::SqliteRow>, sqlx::Error> {
    sqlx::query(sqlx::AssertSqlSafe(format!("{SELECT} WHERE f.id = ?")))
        .bind(id)
        .fetch_optional(conn)
        .await
}

pub async fn view_for(
    state: &AppState,
    actor: &Actor,
    id: &str,
    include_deleted: bool,
) -> ApiResult<Value> {
    let mut conn = state.pool.acquire().await?;
    let row = load_any(&mut conn, id)
        .await?
        .ok_or_else(ApiError::not_found)?;
    guard_visible(
        actor,
        row.get::<Option<String>, _>("author_id").as_deref(),
        row.get::<Option<String>, _>("sector_id").as_deref(),
    )?;
    if !include_deleted && row.get::<Option<String>, _>("deleted_at").is_some() {
        return Err(ApiError::not_found());
    }
    Ok(view_json(&row))
}

pub fn max_day(now: DateTime<chrono::Utc>) -> NaiveDate {
    time::paris_date(now) + Duration::days(1)
}

fn window(day: NaiveDate) -> (String, String) {
    let start = (day - Duration::days(1))
        .and_hms_opt(0, 0, 0)
        .unwrap_or_default();
    let end = (day + Duration::days(2))
        .and_hms_opt(0, 0, 0)
        .unwrap_or_default();
    (time::fmt(start.and_utc()), time::fmt(end.and_utc()))
}

pub struct Point {
    pub kind: &'static str,
    pub id: String,
    pub at: String,
    pub lat: f64,
    pub lon: f64,
    pub sector_id: Option<String>,
}

pub async fn points_of(
    conn: &mut SqliteConnection,
    author: &str,
    day: NaiveDate,
) -> Result<Vec<Point>, sqlx::Error> {
    let (lo, hi) = window(day);
    let rows = sqlx::query(
        "SELECT 'observation' AS kind, id, observed_at AS at, lat, lon, sector_id FROM observations
         WHERE author_id = ?1 AND deleted_at IS NULL AND observed_at >= ?2 AND observed_at < ?3
         UNION ALL
         SELECT 'nest_visit', v.id, v.visited_at, n.lat, n.lon, n.sector_id FROM nest_visits v JOIN nests n ON n.id = v.nest_id
         WHERE v.author_id = ?1 AND v.deleted_at IS NULL AND n.deleted_at IS NULL AND v.visited_at >= ?2 AND v.visited_at < ?3",
    )
    .bind(author)
    .bind(&lo)
    .bind(&hi)
    .fetch_all(conn)
    .await?;
    let mut points: Vec<Point> = rows
        .iter()
        .filter(|r| time::paris_day(&r.get::<String, _>("at")) == Some(day))
        .map(|r| Point {
            kind: if r.get::<String, _>("kind") == "observation" {
                "observation"
            } else {
                "nest_visit"
            },
            id: r.get("id"),
            at: r.get("at"),
            lat: r.get("lat"),
            lon: r.get("lon"),
            sector_id: r.get("sector_id"),
        })
        .collect();
    points.sort_by(|a, b| a.at.cmp(&b.at).then_with(|| a.id.cmp(&b.id)));
    Ok(points)
}

pub fn point_json(p: &Point) -> Value {
    json!({ "kind": p.kind, "id": p.id, "at": p.at, "lat": p.lat, "lon": p.lon })
}

async fn derived_sector(
    conn: &mut SqliteConnection,
    author: &str,
    day: NaiveDate,
) -> Result<Option<String>, sqlx::Error> {
    Ok(points_of(conn, author, day)
        .await?
        .into_iter()
        .find_map(|p| p.sector_id))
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
    let sp = spec::field_day();
    let mut errors: Vec<FieldError> = Vec::new();
    let mut vals = validate(&sp.fields, obj, &mut errors);
    let day = vals
        .get("day")
        .and_then(Value::as_str)
        .and_then(|d| NaiveDate::parse_from_str(d, "%Y-%m-%d").ok());
    if let Some(d) = day
        && d > max_day(state.clock.now())
    {
        errors.push(FieldError::new("day", "must not be later than tomorrow"));
    }
    if !errors.is_empty() {
        return Err(ApiError::validation(errors));
    }
    let day = day.unwrap_or_default();
    let id = vals["id"].as_str().unwrap_or_default().to_string();
    let now = time::now();
    if vals["updated_at"]
        .as_str()
        .is_some_and(|u| u > time::offset_now(Duration::minutes(5)).as_str())
    {
        vals.insert("updated_at".into(), Value::String(now));
    }

    let mut tx = state.pool.begin_with("BEGIN IMMEDIATE").await?;
    crate::history::begin_as(&mut tx, actor, &state.clock.stamp()).await?;
    if let Some(sector) = vals.get("sector_id").and_then(Value::as_str) {
        let n: i64 = sqlx::query_scalar("SELECT COUNT(*) FROM sectors WHERE id = ?")
            .bind(sector)
            .fetch_one(&mut *tx)
            .await?;
        if n == 0 {
            return Err(ApiError::invalid("sector_id", "unknown sector"));
        }
    }
    let existing = sqlx::query(
        "SELECT author_id, sector_id, updated_at, deleted_at FROM field_days WHERE id = ?",
    )
    .bind(&id)
    .fetch_optional(&mut *tx)
    .await?;
    let mut author: Option<String> = Some(actor.id.clone());
    let mut foreign_admin = false;
    if let Some(row) = &existing {
        author = row.get("author_id");
        let sector: Option<String> = row.get("sector_id");
        foreign_admin = actor.guard_any_content(author.as_deref())?;
        if !actor.can_edit(author.as_deref(), sector.as_deref()) {
            return Err(ApiError::forbidden("forbidden"));
        }
        keep_moderated_trash(&mut tx, actor, "field_day", &id, row, &mut vals).await?;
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
    if vals.get("sector_id").is_none_or(Value::is_null)
        && let Some(a) = &author
        && let Some(s) = derived_sector(&mut tx, a, day).await?
    {
        vals.insert("sector_id".into(), Value::String(s));
    }
    if existing.is_some() {
        let sector = vals.get("sector_id").and_then(Value::as_str);
        if !actor.is_author(author.as_deref()) && !actor.privileged_on(sector) {
            return Err(ApiError::forbidden("forbidden"));
        }
    }
    if vals.get("deleted_at").is_none_or(Value::is_null)
        && let Some(a) = &author
    {
        let clash = sqlx::query(sqlx::AssertSqlSafe(format!(
            "{SELECT} WHERE f.author_id = ? AND f.day = ? AND f.deleted_at IS NULL AND f.id != ?"
        )))
        .bind(a)
        .bind(day.format("%Y-%m-%d").to_string())
        .bind(&id)
        .fetch_optional(&mut *tx)
        .await?;
        if let Some(row) = clash {
            let visible = visible_to(
                actor,
                row.get::<Option<String>, _>("author_id").as_deref(),
                row.get::<Option<String>, _>("sector_id").as_deref(),
            );
            let mut e = ApiError::conflict("field_day_exists");
            if visible {
                e.server_record = Some(Box::new(view_json(&row)));
            }
            return Err(e);
        }
    }
    if existing.is_none() {
        let staff: i64 = sqlx::query_scalar("SELECT staff FROM users WHERE id = ?")
            .bind(&actor.id)
            .fetch_one(&mut *tx)
            .await?;
        vals.insert("staff".into(), Value::from(staff));
    }
    let seq = db::next_seq(&mut tx).await?;
    vals.insert("author_id".into(), author.map_or(Value::Null, Value::from));
    vals.insert("updated_by".into(), Value::from(actor.id.clone()));
    vals.insert("seq".into(), Value::from(seq));
    upsert(
        &mut tx,
        "field_days",
        &vals,
        &["id", "created_at", "author_id", "staff"],
    )
    .await?;
    if foreign_admin {
        super::nests::content_event(
            &mut tx,
            actor,
            "content_updated",
            ("field_day", &id),
            vals["author_id"].as_str(),
            &state.clock.stamp(),
        )
        .await?;
    }
    crate::history::commit(tx).await?;
    Ok((id, Outcome::Applied))
}

pub async fn soft_delete(state: &AppState, actor: &Actor, id: &str) -> ApiResult<()> {
    let mut tx = state.pool.begin_with("BEGIN IMMEDIATE").await?;
    crate::history::begin_as(&mut tx, actor, &state.clock.stamp()).await?;
    let row = sqlx::query("SELECT author_id, sector_id, deleted_at FROM field_days WHERE id = ?")
        .bind(id)
        .fetch_optional(&mut *tx)
        .await?;
    let Some(row) = row else {
        return Err(ApiError::not_found());
    };
    let author = row.get::<Option<String>, _>("author_id");
    let sector = row.get::<Option<String>, _>("sector_id");
    guard_visible(actor, author.as_deref(), sector.as_deref())?;
    if row.get::<Option<String>, _>("deleted_at").is_some() {
        return Ok(());
    }
    let now = state.clock.stamp();
    if actor.guard_any_content(author.as_deref())? {
        super::nests::content_deleted(&mut tx, actor, "field_day", id, author.as_deref(), &now)
            .await?;
    }
    let seq = db::next_seq(&mut tx).await?;
    sqlx::query(
        "UPDATE field_days SET deleted_at = ?1, updated_at = ?1, seq = ?2, updated_by = ?4 WHERE id = ?3",
    )
    .bind(&now)
    .bind(seq)
    .bind(id)
    .bind(&actor.id)
    .execute(&mut *tx)
    .await?;
    crate::history::commit(tx).await?;
    Ok(())
}

#[derive(Default)]
pub struct Query {
    pub year: Option<i64>,
    pub sector_id: Option<String>,
    pub author_id: Option<String>,
    pub mine: bool,
}

pub async fn fetch(
    conn: &mut SqliteConnection,
    actor: &Actor,
    q: &Query,
    ascending: bool,
) -> Result<Vec<sqlx::sqlite::SqliteRow>, sqlx::Error> {
    let mut qb = sqlx::QueryBuilder::<sqlx::Sqlite>::new(SELECT);
    qb.push(" WHERE f.deleted_at IS NULL");
    if q.mine {
        qb.push(" AND f.author_id = ").push_bind(actor.id.clone());
    } else if !actor.manages_content() {
        qb.push(" AND (f.author_id = ").push_bind(actor.id.clone());
        if actor.role.can_hold_sectors() && !actor.sectors.is_empty() {
            qb.push(" OR f.sector_id IN (");
            let mut sep = qb.separated(", ");
            for s in &actor.sectors {
                sep.push_bind(s.clone());
            }
            qb.push(")");
        }
        qb.push(")");
    }
    if let Some(y) = q.year {
        qb.push(" AND CAST(substr(f.day, 1, 4) AS INTEGER) = ")
            .push_bind(y);
    }
    if let Some(s) = &q.sector_id {
        qb.push(" AND f.sector_id = ").push_bind(s.clone());
    }
    if let Some(a) = &q.author_id {
        qb.push(" AND f.author_id = ").push_bind(a.clone());
    }
    qb.push(if ascending {
        " ORDER BY f.day, f.id"
    } else {
        " ORDER BY f.day DESC, f.id"
    });
    qb.push(" LIMIT ").push_bind(LIST_MAX);
    qb.build().fetch_all(conn).await
}

#[derive(Default, Clone, Copy)]
struct Sums {
    days: i64,
    km: i64,
    minutes: i64,
}

impl Sums {
    fn add(&mut self, item: &Value) {
        self.days += 1;
        self.km += item["counted_km"].as_i64().unwrap_or(0);
        self.minutes += item["duration_min"].as_i64().unwrap_or(0);
    }

    fn json(self) -> Value {
        json!({ "days": self.days, "km": self.km, "minutes": self.minutes })
    }
}

pub fn page(items: Vec<Value>) -> Value {
    let mut total = Sums::default();
    let mut seasons: std::collections::BTreeMap<i64, Sums> = Default::default();
    for item in &items {
        total.add(item);
        let year = item["day"]
            .as_str()
            .and_then(|d| d.get(..4))
            .and_then(|y| y.parse::<i64>().ok())
            .unwrap_or(0);
        seasons.entry(year).or_default().add(item);
    }
    let seasons: Vec<Value> = seasons
        .into_iter()
        .rev()
        .map(|(year, sums)| {
            let mut v = sums.json();
            v["year"] = year.into();
            v
        })
        .collect();
    json!({ "items": items, "totals": total.json(), "seasons": seasons })
}
