use crate::domain::actor::Actor;
use crate::domain::project;
use crate::domain::reference::{round3, wilson};
use crate::domain::spec::{self, Obj, row_json};
use crate::domain::store::{ELIGIBLE_USER, eligibility_cutoff};
use crate::domain::time;
use chrono::{DateTime, Datelike, Duration, NaiveDate, Utc, Weekday};
use hmac::{Hmac, KeyInit, Mac};
use serde_json::{Map, Value, json};
use sha2::Sha256;
use sqlx::{QueryBuilder, Row, Sqlite, SqlitePool};
use std::collections::HashMap;

pub type Cells = Vec<Value>;

pub const OBS_COLUMNS: [&str; 24] = [
    "obs_id",
    "observed_on",
    "year",
    "iso_week",
    "species",
    "sex",
    "breeding_index",
    "tag_status",
    "wing_tag_code",
    "ring_number",
    "melanistic",
    "count",
    "lat",
    "lon",
    "location_precision",
    "region_code",
    "departement_code",
    "sector_id",
    "nest_id",
    "observer_pid",
    "votes_up",
    "votes_down",
    "score",
    "photo_count",
];

pub const NEST_COLUMNS: [&str; 50] = [
    "nest_id",
    "season_year",
    "species",
    "sheet_type",
    "nest_type",
    "status",
    "lat",
    "lon",
    "region_code",
    "departement_code",
    "sector_id",
    "pair_found_on",
    "nest_found_on",
    "first_visit_on",
    "laying_estimated_on",
    "fledging_on",
    "harvest_on",
    "harvest_precision",
    "brood_stage_first_visit",
    "drone_used",
    "drone_flights",
    "eggs_count",
    "laying_code",
    "eggs_unhatched",
    "chicks_max",
    "chicks_dead_in_nest",
    "chicks_missing",
    "chicks_ringed",
    "fledged_before_harvest",
    "fledged_after_harvest",
    "fledged_total",
    "fledged_ringed",
    "dead_after_fledging",
    "habitat",
    "protection_method",
    "stakes",
    "protection_installed_on",
    "protection_removed_on",
    "protection_moves_count",
    "protection_moves_total_m",
    "male_identity",
    "male_tag_code",
    "male_ring",
    "male_melanistic",
    "female_identity",
    "female_tag_code",
    "female_ring",
    "female_melanistic",
    "farmer_agreement",
    "observer_pid",
];

pub const NEST_EXACT_AFTER_ID: [&str; 4] =
    ["national_code", "local_code", "commune_insee", "lieu_dit"];
pub const NEST_EXACT_TAIL: [&str; 2] = ["failure_cause", "remarks"];

pub const VISIT_COLUMNS: [&str; 5] = [
    "visit_id",
    "nest_id",
    "visited_on",
    "eggs_seen",
    "chicks_seen",
];

pub const CHICK_COLUMNS: [&str; 9] = [
    "chick_id",
    "nest_id",
    "ring_number",
    "sex",
    "weight_g",
    "wing_mm",
    "ringed_on",
    "age_days",
    "birth_on",
];

pub fn nest_columns(exact: bool) -> Vec<&'static str> {
    if !exact {
        return NEST_COLUMNS.to_vec();
    }
    let mut cols = vec![NEST_COLUMNS[0]];
    cols.extend(NEST_EXACT_AFTER_ID);
    cols.extend(&NEST_COLUMNS[1..]);
    cols.extend(NEST_EXACT_TAIL);
    cols
}

pub fn pid(salt: &str, user_id: Option<&str>) -> Value {
    let Some(id) = user_id else {
        return Value::Null;
    };
    let mut mac = Hmac::<Sha256>::new_from_slice(salt.as_bytes()).expect("hmac accepts any key");
    mac.update(id.as_bytes());
    let digest = mac.finalize().into_bytes();
    let hex: String = digest.iter().map(|b| format!("{b:02x}")).collect();
    Value::String(hex[..12].to_string())
}

fn last_sunday(year: i32, month: u32) -> NaiveDate {
    let mut d = NaiveDate::from_ymd_opt(year, month, 31).expect("31 days");
    while d.weekday() != Weekday::Sun {
        d -= Duration::days(1);
    }
    d
}

pub fn paris_date(utc: DateTime<Utc>) -> NaiveDate {
    let year = utc.year();
    let switch = |month| {
        last_sunday(year, month)
            .and_hms_opt(1, 0, 0)
            .expect("valid time")
            .and_utc()
    };
    let summer = utc >= switch(3) && utc < switch(10);
    (utc + Duration::hours(if summer { 2 } else { 1 })).date_naive()
}

pub fn public_date(raw: &str) -> Option<NaiveDate> {
    if time::valid_date(raw) {
        return NaiveDate::parse_from_str(raw, "%Y-%m-%d").ok();
    }
    local_date(raw)
}

pub fn local_date(ts: &str) -> Option<NaiveDate> {
    time::parse(ts).map(paris_date)
}

fn get(m: &Obj, k: &str) -> Value {
    m.get(k).cloned().unwrap_or(Value::Null)
}

fn round2(v: f64) -> f64 {
    (v * 100.0).round() / 100.0
}

#[derive(Default, Clone)]
pub struct ObsFilter {
    pub species: Vec<String>,
    pub from: Option<NaiveDate>,
    pub to: Option<NaiveDate>,
    pub region: Option<String>,
    pub departement: Option<String>,
}

#[derive(Default, Clone)]
pub struct NestFilter {
    pub year: Option<i64>,
    pub species: Vec<String>,
    pub region: Option<String>,
    pub departement: Option<String>,
    pub sector_id: Option<String>,
    pub sectors: Option<Vec<String>>,
    pub nest_id: Option<String>,
}

fn push_in(qb: &mut QueryBuilder<Sqlite>, column: &str, values: &[String]) {
    qb.push(format!(" AND {column} IN ("));
    let mut sep = qb.separated(", ");
    for v in values {
        sep.push_bind(v.clone());
    }
    qb.push(")");
}

async fn counted_votes(pool: &SqlitePool) -> Result<HashMap<String, (i64, i64)>, sqlx::Error> {
    let sql = format!(
        "SELECT v.observation_id AS id,
                COALESCE(SUM(CASE WHEN v.value = 1 THEN 1 ELSE 0 END), 0) AS up,
                COALESCE(SUM(CASE WHEN v.value = -1 THEN 1 ELSE 0 END), 0) AS down
         FROM votes v JOIN users u ON u.id = v.voter_id
         WHERE {ELIGIBLE_USER} GROUP BY v.observation_id"
    );
    let rows = sqlx::query(sqlx::AssertSqlSafe(sql))
        .bind(eligibility_cutoff())
        .fetch_all(pool)
        .await?;
    Ok(rows
        .iter()
        .map(|r| (r.get("id"), (r.get("up"), r.get("down"))))
        .collect())
}

pub async fn observations(
    pool: &SqlitePool,
    grid_m: f64,
    salt: &str,
    f: &ObsFilter,
) -> Result<Vec<Cells>, sqlx::Error> {
    let mut qb = QueryBuilder::<Sqlite>::new(
        "SELECT o.*, (SELECT COUNT(*) FROM photos p WHERE p.observation_id = o.id AND p.deleted_at IS NULL) AS photo_count
         FROM observations o WHERE o.deleted_at IS NULL",
    );
    if !f.species.is_empty() {
        push_in(&mut qb, "o.species", &f.species);
    }
    if let Some(d) = f.from {
        qb.push(" AND o.observed_at >= ")
            .push_bind(format!("{}T00:00:00.000Z", d - Duration::days(1)));
    }
    if let Some(d) = f.to {
        qb.push(" AND o.observed_at < ")
            .push_bind(format!("{}T00:00:00.000Z", d + Duration::days(2)));
    }
    if let Some(v) = &f.region {
        qb.push(" AND o.region_code = ").push_bind(v.clone());
    }
    if let Some(v) = &f.departement {
        qb.push(" AND o.departement_code = ").push_bind(v.clone());
    }
    qb.push(" ORDER BY o.observed_at, o.id");
    let rows = qb.build().fetch_all(pool).await?;
    let votes = counted_votes(pool).await?;
    let sp = spec::observation();
    let viewer = Actor::anonymous();
    let mut out = Vec::with_capacity(rows.len());
    for row in &rows {
        let mut m = row_json(row, &sp.fields, sp.server_cols);
        project::observation(&mut m, &viewer, grid_m);
        if m.get("location_precision").and_then(Value::as_str) == Some("exact") {
            for k in ["lat", "lon"] {
                let v = m.get(k).and_then(Value::as_f64).unwrap_or(0.0);
                m.insert(k.into(), Value::from(round2(v)));
            }
            m.insert("location_precision".into(), Value::from("rounded"));
        }
        let id = get(&m, "id").as_str().unwrap_or_default().to_string();
        let (up, down) = votes.get(&id).copied().unwrap_or((0, 0));
        let date = m
            .get("observed_at")
            .and_then(Value::as_str)
            .and_then(local_date);
        if !date.is_some_and(|d| f.from.is_none_or(|a| d >= a) && f.to.is_none_or(|b| d <= b)) {
            continue;
        }
        let read = m.get("tag_status").and_then(Value::as_str) == Some("read");
        let author = m.get("author_id").and_then(Value::as_str);
        let cells: Cells = OBS_COLUMNS
            .iter()
            .map(|c| match *c {
                "obs_id" => Value::from(id.clone()),
                "observed_on" => date.map_or(Value::Null, |d| Value::from(d.to_string())),
                "year" => date.map_or(Value::Null, |d| Value::from(d.year())),
                "iso_week" => date.map_or(Value::Null, |d| Value::from(d.iso_week().week())),
                "wing_tag_code" | "ring_number" if !read => Value::Null,
                "observer_pid" => pid(salt, author),
                "votes_up" => Value::from(up),
                "votes_down" => Value::from(down),
                "score" => Value::from(round3(wilson(up, down))),
                "photo_count" => Value::from(row.get::<i64, _>("photo_count")),
                other => get(&m, other),
            })
            .collect();
        out.push(cells);
    }
    Ok(out)
}

fn nest_cell(m: &Obj, column: &str, salt: &str) -> Value {
    match column {
        "nest_id" => get(m, "id"),
        "protection_moves_count" => Value::from(
            m.get("protection_moves")
                .and_then(Value::as_array)
                .map_or(0, Vec::len) as i64,
        ),
        "observer_pid" => pid(salt, m.get("author_id").and_then(Value::as_str)),
        other => get(m, other),
    }
}

pub async fn nests(
    pool: &SqlitePool,
    viewer: &Actor,
    grid_m: f64,
    salt: &str,
    f: &NestFilter,
    exact: bool,
) -> Result<Vec<Cells>, sqlx::Error> {
    let mut qb = QueryBuilder::<Sqlite>::new("SELECT n.* FROM nests n WHERE n.deleted_at IS NULL");
    if let Some(y) = f.year {
        qb.push(" AND n.season_year = ").push_bind(y);
    }
    if !f.species.is_empty() {
        push_in(&mut qb, "n.species", &f.species);
    }
    if let Some(v) = &f.region {
        qb.push(" AND n.region_code = ").push_bind(v.clone());
    }
    if let Some(v) = &f.departement {
        qb.push(" AND n.departement_code = ").push_bind(v.clone());
    }
    if let Some(v) = &f.sector_id {
        qb.push(" AND n.sector_id = ").push_bind(v.clone());
    }
    if let Some(v) = &f.nest_id {
        qb.push(" AND n.id = ").push_bind(v.clone());
    }
    if let Some(sectors) = &f.sectors {
        if sectors.is_empty() {
            qb.push(" AND 0");
        } else {
            push_in(&mut qb, "n.sector_id", sectors);
        }
    }
    qb.push(" ORDER BY n.season_year, n.id");
    let rows = qb.build().fetch_all(pool).await?;
    let sp = spec::nest();
    let columns = nest_columns(exact);
    let mut out = Vec::with_capacity(rows.len());
    for row in &rows {
        let mut m = row_json(row, &sp.fields, sp.server_cols);
        project::nest(&mut m, viewer, grid_m);
        out.push(columns.iter().map(|c| nest_cell(&m, c, salt)).collect());
    }
    Ok(out)
}

pub async fn visits(pool: &SqlitePool) -> Result<Vec<Cells>, sqlx::Error> {
    let rows = sqlx::query(
        "SELECT v.id, v.nest_id, v.visited_at, v.eggs_seen, v.chicks_seen
         FROM nest_visits v JOIN nests n ON n.id = v.nest_id
         WHERE v.deleted_at IS NULL AND n.deleted_at IS NULL ORDER BY v.visited_at, v.id",
    )
    .fetch_all(pool)
    .await?;
    Ok(rows
        .iter()
        .map(|r| {
            let on = local_date(&r.get::<String, _>("visited_at"))
                .map_or(Value::Null, |d| Value::from(d.to_string()));
            vec![
                Value::from(r.get::<String, _>("id")),
                Value::from(r.get::<String, _>("nest_id")),
                on,
                r.get::<Option<i64>, _>("eggs_seen")
                    .map_or(Value::Null, Value::from),
                r.get::<Option<i64>, _>("chicks_seen")
                    .map_or(Value::Null, Value::from),
            ]
        })
        .collect())
}

pub async fn chicks(pool: &SqlitePool) -> Result<Vec<Cells>, sqlx::Error> {
    let rows = sqlx::query(
        "SELECT c.id, c.nest_id, c.ring_number, c.sex, c.weight_g, c.wing_mm, c.ringed_on, c.age_days, c.birth_on
         FROM nest_chicks c JOIN nests n ON n.id = c.nest_id
         WHERE c.deleted_at IS NULL AND n.deleted_at IS NULL ORDER BY n.season_year, c.nest_id, c.id",
    )
    .fetch_all(pool)
    .await?;
    let text = |r: &sqlx::sqlite::SqliteRow, k: &str| {
        r.get::<Option<String>, _>(k)
            .map_or(Value::Null, Value::from)
    };
    let int = |r: &sqlx::sqlite::SqliteRow, k: &str| {
        r.get::<Option<i64>, _>(k).map_or(Value::Null, Value::from)
    };
    Ok(rows
        .iter()
        .map(|r| {
            vec![
                text(r, "id"),
                text(r, "nest_id"),
                text(r, "ring_number"),
                text(r, "sex"),
                int(r, "weight_g"),
                int(r, "wing_mm"),
                text(r, "ringed_on"),
                int(r, "age_days"),
                text(r, "birth_on"),
            ]
        })
        .collect())
}

pub fn csv_bytes(columns: &[&str], rows: &[Cells]) -> Vec<u8> {
    let mut w = csv::Writer::from_writer(Vec::new());
    w.write_record(columns).expect("write to memory");
    for row in rows {
        let cells: Vec<String> = row
            .iter()
            .map(|v| match v {
                Value::Null => String::new(),
                Value::String(s) => s.clone(),
                other => other.to_string(),
            })
            .collect();
        w.write_record(&cells).expect("write to memory");
    }
    w.into_inner().expect("flush to memory")
}

pub fn observations_geojson(rows: &[Cells]) -> Vec<u8> {
    let features: Vec<Value> = rows
        .iter()
        .map(|row| {
            let mut props = Map::new();
            let mut coords = [0.0_f64; 2];
            for (c, v) in OBS_COLUMNS.iter().zip(row) {
                match *c {
                    "lat" => coords[1] = v.as_f64().unwrap_or(0.0),
                    "lon" => coords[0] = v.as_f64().unwrap_or(0.0),
                    other => {
                        props.insert(other.into(), v.clone());
                    }
                }
            }
            json!({
                "type": "Feature",
                "properties": props,
                "geometry": { "type": "Point", "coordinates": coords },
            })
        })
        .collect();
    serde_json::to_vec(&json!({ "type": "FeatureCollection", "features": features }))
        .expect("serialize json")
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn known_answer_pseudonymous_id() {
        assert_eq!(
            pid("known-answer-salt", Some("user-1")),
            Value::String("f81cb4b1cf50".into())
        );
        assert_eq!(pid("known-answer-salt", None), Value::Null);
    }
}
