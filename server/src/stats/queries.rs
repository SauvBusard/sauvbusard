use crate::geo;
use chrono::{Datelike, NaiveDate};
use serde_json::{Value, json};
use sqlx::{QueryBuilder, Sqlite, SqlitePool};
use std::collections::BTreeMap;

static OBS_LOCAL: std::sync::LazyLock<String> =
    std::sync::LazyLock::new(|| crate::domain::time::paris_sql("observed_at"));
static VISIT_LOCAL: std::sync::LazyLock<String> =
    std::sync::LazyLock::new(|| crate::domain::time::paris_sql("v.visited_at"));
static OBS_YEAR: std::sync::LazyLock<String> =
    std::sync::LazyLock::new(|| format!("CAST(substr({}, 1, 4) AS INTEGER)", *OBS_LOCAL));

#[derive(Clone, Default)]
pub struct Filter {
    pub year: Option<i64>,
    pub species: Vec<String>,
    pub region: Option<String>,
    pub departement: Option<String>,
    pub sector_id: Option<String>,
    pub territory: Option<(Vec<String>, bool)>,
}

#[derive(Clone, Copy)]
pub enum Level {
    Region,
    Departement,
}

impl Level {
    fn column(self) -> &'static str {
        match self {
            Level::Region => "region_code",
            Level::Departement => "departement_code",
        }
    }
}

impl Filter {
    fn push(&self, qb: &mut QueryBuilder<Sqlite>, year_expr: &str, prefix: &str) {
        if let Some(y) = self.year {
            qb.push(format!(" AND {year_expr} = ")).push_bind(y);
        }
        if !self.species.is_empty() {
            qb.push(format!(" AND {prefix}species IN ("));
            let mut sep = qb.separated(", ");
            for s in &self.species {
                sep.push_bind(s.clone());
            }
            qb.push(")");
        }
        if let Some(v) = &self.region {
            qb.push(format!(" AND {prefix}region_code = "))
                .push_bind(v.clone());
        }
        if let Some(v) = &self.departement {
            qb.push(format!(" AND {prefix}departement_code = "))
                .push_bind(v.clone());
        }
        if let Some(v) = &self.sector_id {
            qb.push(format!(" AND {prefix}sector_id = "))
                .push_bind(v.clone());
        }
        if let Some((codes, inside)) = &self.territory {
            crate::domain::territory::push_scope(
                qb,
                &format!("{prefix}departement_code"),
                codes,
                *inside,
            );
        }
    }
}

#[derive(Default, Clone)]
struct Agg {
    nests: i64,
    located: i64,
    intervention: i64,
    failed: i64,
    success: i64,
    fledged: i64,
    thanks: i64,
    observations: i64,
    observers: i64,
}

type Groups = BTreeMap<Option<String>, Agg>;
type NestRow = (Option<String>, i64, i64, i64, i64, i64, i64, i64);

fn ratio(num: i64, den: i64, scale: i64) -> Option<f64> {
    if den == 0 {
        return None;
    }
    let rounded = (2 * num * scale + den) / (2 * den);
    Some(rounded as f64 / scale as f64)
}

fn rate(a: &Agg) -> Value {
    ratio(a.success, a.success + a.failed, 1000).map_or(Value::Null, Value::from)
}

async fn nest_groups(
    pool: &SqlitePool,
    f: &Filter,
    key: &str,
    groups: &mut Groups,
) -> Result<(), sqlx::Error> {
    let fledged = "COALESCE(fledged_before_harvest, 0) + COALESCE(fledged_after_harvest, 0)";
    let mut qb = QueryBuilder::<Sqlite>::new(format!(
        "SELECT CAST({key} AS TEXT) AS k, COUNT(*),
                COALESCE(SUM(sheet_type = 'NID' AND status != 'suspected'), 0),
                COALESCE(SUM(protection_method != 'NON'), 0),
                COALESCE(SUM(status IN ('failed', 'failed_protected')), 0),
                COALESCE(SUM(status IN ('fledged', 'fledged_cleared')), 0),
                COALESCE(SUM({fledged}), 0),
                COALESCE(SUM(CASE WHEN protection_method NOT IN ('NON', 'NTM') THEN {fledged} ELSE 0 END), 0)
         FROM nests WHERE deleted_at IS NULL"
    ));
    f.push(&mut qb, "season_year", "");
    qb.push(" GROUP BY k");
    let rows: Vec<NestRow> = qb.build_query_as().fetch_all(pool).await?;
    for (k, nests, located, intervention, failed, success, fledged, thanks) in rows {
        let a = groups.entry(k).or_default();
        a.nests = nests;
        a.located = located;
        a.intervention = intervention;
        a.failed = failed;
        a.success = success;
        a.fledged = fledged;
        a.thanks = thanks;
    }
    Ok(())
}

async fn observation_groups(
    pool: &SqlitePool,
    f: &Filter,
    key: &str,
    groups: &mut Groups,
) -> Result<(), sqlx::Error> {
    let mut qb = QueryBuilder::<Sqlite>::new(format!(
        "SELECT CAST({key} AS TEXT) AS k, COUNT(*) FROM observations WHERE deleted_at IS NULL"
    ));
    f.push(&mut qb, &OBS_YEAR, "");
    qb.push(" GROUP BY k");
    let rows: Vec<(Option<String>, i64)> = qb.build_query_as().fetch_all(pool).await?;
    for (k, n) in rows {
        groups.entry(k).or_default().observations = n;
    }
    let mut qb = QueryBuilder::<Sqlite>::new(format!(
        "SELECT k, COUNT(DISTINCT author_id) FROM (
           SELECT CAST({} AS TEXT) AS k, author_id FROM nests WHERE deleted_at IS NULL",
        nest_key(key)
    ));
    f.push(&mut qb, "season_year", "");
    qb.push(format!(
        " UNION ALL SELECT CAST({key} AS TEXT), author_id FROM observations WHERE deleted_at IS NULL"
    ));
    f.push(&mut qb, &OBS_YEAR, "");
    qb.push(") GROUP BY k");
    let rows: Vec<(Option<String>, i64)> = qb.build_query_as().fetch_all(pool).await?;
    for (k, n) in rows {
        groups.entry(k).or_default().observers = n;
    }
    Ok(())
}

fn nest_key(obs_key: &str) -> &str {
    if obs_key == OBS_YEAR.as_str() {
        "season_year"
    } else {
        obs_key
    }
}

async fn grouped(
    pool: &SqlitePool,
    f: &Filter,
    obs_key: &str,
    with_observations: bool,
) -> Result<Groups, sqlx::Error> {
    let mut groups = Groups::new();
    nest_groups(pool, f, nest_key(obs_key), &mut groups).await?;
    if with_observations {
        observation_groups(pool, f, obs_key, &mut groups).await?;
    }
    Ok(groups)
}

fn species_row(species: Option<&str>, a: &Agg) -> Value {
    json!({
        "species": species,
        "pairs_observed": a.nests,
        "nests_located": a.located,
        "nests_with_intervention": a.intervention,
        "nests_failed": a.failed,
        "nests_success": a.success,
        "success_rate": rate(a),
        "fledged_total": a.fledged,
        "fledged_thanks_to_protection": a.thanks,
        "observations": a.observations,
        "observers": a.observers,
    })
}

pub async fn summary(pool: &SqlitePool, f: Filter) -> Result<Value, sqlx::Error> {
    let by_species = grouped(pool, &f, "species", true).await?;
    let all = grouped(pool, &f, "'all'", true).await?;
    let totals = all
        .get(&Some("all".to_string()))
        .cloned()
        .unwrap_or_default();
    let rows: Vec<Value> = by_species
        .iter()
        .filter_map(|(k, a)| k.as_deref().map(|s| species_row(Some(s), a)))
        .collect();
    Ok(json!({
        "year": f.year,
        "species": rows,
        "totals": species_row(None, &totals),
    }))
}

fn area_name(level: Level, code: &str) -> String {
    geo::departements()
        .iter()
        .find_map(|d| match level {
            Level::Departement => (d.code == code).then(|| d.name.clone()),
            Level::Region => (d.region_code == code).then(|| d.region_name.clone()),
        })
        .unwrap_or_else(|| code.to_string())
}

pub async fn areas(pool: &SqlitePool, f: Filter, level: Level) -> Result<Value, sqlx::Error> {
    let groups = grouped(pool, &f, level.column(), true).await?;
    let rows: Vec<Value> = groups
        .iter()
        .filter_map(|(k, a)| {
            let code = k.as_deref()?;
            Some(json!({
                "code": code,
                "name": area_name(level, code),
                "observations": a.observations,
                "observers": a.observers,
                "nests": a.nests,
                "nests_success": a.success,
                "nests_failed": a.failed,
                "success_rate": rate(a),
                "fledged_total": a.fledged,
            }))
        })
        .collect();
    Ok(Value::Array(rows))
}

pub async fn years(pool: &SqlitePool, f: Filter) -> Result<Value, sqlx::Error> {
    let groups = grouped(pool, &f, &OBS_YEAR, true).await?;
    let rows: Vec<Value> = groups
        .iter()
        .filter_map(|(k, a)| {
            let year: i64 = k.as_deref()?.parse().ok()?;
            Some(json!({
                "year": year,
                "observations": a.observations,
                "observers": a.observers,
                "nests": a.nests,
                "nests_success": a.success,
                "nests_failed": a.failed,
                "success_rate": rate(a),
                "fledged_total": a.fledged,
                "fledged_per_success": ratio(a.fledged, a.success, 100),
            }))
        })
        .collect();
    Ok(Value::Array(rows))
}

pub async fn breakdown(pool: &SqlitePool, f: Filter, column: &str) -> Result<Value, sqlx::Error> {
    let groups = grouped(pool, &f, column, false).await?;
    let mut rows: Vec<(&Option<String>, &Agg)> = groups.iter().collect();
    rows.sort_by(|a, b| {
        b.1.nests
            .cmp(&a.1.nests)
            .then_with(|| a.0.is_none().cmp(&b.0.is_none()))
            .then_with(|| a.0.cmp(b.0))
    });
    Ok(Value::Array(
        rows.into_iter()
            .map(|(k, a)| {
                json!({
                    "code": k,
                    "nests": a.nests,
                    "nests_success": a.success,
                    "nests_failed": a.failed,
                    "success_rate": rate(a),
                    "fledged_total": a.fledged,
                })
            })
            .collect(),
    ))
}

type Weeks = BTreeMap<u32, [i64; 5]>;

fn add_weeks(
    weeks: &mut Weeks,
    rows: Vec<(String, i64, i64)>,
    first: usize,
    second: Option<usize>,
) {
    for (day, a, b) in rows {
        let Ok(d) = NaiveDate::parse_from_str(&day, "%Y-%m-%d") else {
            continue;
        };
        let slot = weeks.entry(d.iso_week().week()).or_default();
        slot[first] += a;
        if let Some(s) = second {
            slot[s] += b;
        }
    }
}

pub async fn phenology(pool: &SqlitePool, f: Filter) -> Result<Value, sqlx::Error> {
    let mut weeks = Weeks::new();
    let mut qb = QueryBuilder::<Sqlite>::new(format!(
        "SELECT substr({}, 1, 10) AS d, COUNT(*), COALESCE(SUM(breeding_index >= 2), 0)
         FROM observations WHERE deleted_at IS NULL",
        *OBS_LOCAL
    ));
    f.push(&mut qb, &OBS_YEAR, "");
    qb.push(" GROUP BY d");
    let rows = qb.build_query_as().fetch_all(pool).await?;
    add_weeks(&mut weeks, rows, 0, Some(1));
    for (column, slot) in [
        ("laying_estimated_on", 2),
        ("fledging_on", 3),
        ("harvest_on", 4),
    ] {
        let mut qb = QueryBuilder::<Sqlite>::new(format!(
            "SELECT {column} AS d, COUNT(*), 0 FROM nests WHERE deleted_at IS NULL AND {column} IS NOT NULL"
        ));
        f.push(&mut qb, "season_year", "");
        qb.push(" GROUP BY d");
        let rows = qb.build_query_as().fetch_all(pool).await?;
        add_weeks(&mut weeks, rows, slot, None);
    }
    Ok(Value::Array(
        weeks
            .into_iter()
            .map(|(week, c)| {
                json!({
                    "week": week,
                    "observations": c[0],
                    "breeding_observations": c[1],
                    "laying": c[2],
                    "fledging": c[3],
                    "harvest": c[4],
                })
            })
            .collect(),
    ))
}

#[derive(Default)]
struct EffortAgg {
    observers: i64,
    observer_days: i64,
    observations: i64,
    visits: i64,
}

fn effort_row(month: Option<i64>, a: &EffortAgg) -> Value {
    json!({
        "month": month,
        "observers": a.observers,
        "observer_days": a.observer_days,
        "observations": a.observations,
        "nest_visits": a.visits,
        "observations_per_observer_day": ratio(a.observations, a.observer_days, 100),
    })
}

pub async fn effort(pool: &SqlitePool, f: Filter) -> Result<Value, sqlx::Error> {
    let visit_year = format!("CAST(substr({}, 1, 4) AS INTEGER)", *VISIT_LOCAL);
    let (obs, visit) = (OBS_LOCAL.as_str(), VISIT_LOCAL.as_str());
    let mut qb = QueryBuilder::<Sqlite>::new(format!(
        "SELECT m, COUNT(DISTINCT author_id), COUNT(DISTINCT author_id || '|' || d), COALESCE(SUM(is_obs), 0), COALESCE(SUM(1 - is_obs), 0) FROM (
           SELECT author_id, substr({obs}, 1, 10) AS d, CAST(substr({obs}, 6, 2) AS INTEGER) AS m, 1 AS is_obs
           FROM observations WHERE deleted_at IS NULL"
    ));
    f.push(&mut qb, &OBS_YEAR, "");
    qb.push(format!(
        " UNION ALL
           SELECT v.author_id, substr({visit}, 1, 10), CAST(substr({visit}, 6, 2) AS INTEGER), 0
           FROM nest_visits v JOIN nests n ON n.id = v.nest_id
           WHERE v.deleted_at IS NULL AND n.deleted_at IS NULL"
    ));
    f.push(&mut qb, &visit_year, "n.");
    qb.push(") GROUP BY m");
    let months: Vec<(i64, i64, i64, i64, i64)> = qb.build_query_as().fetch_all(pool).await?;

    let mut qb = QueryBuilder::<Sqlite>::new(format!(
        "SELECT COUNT(DISTINCT author_id), COUNT(DISTINCT author_id || '|' || d), COALESCE(SUM(is_obs), 0), COALESCE(SUM(1 - is_obs), 0) FROM (
           SELECT author_id, substr({obs}, 1, 10) AS d, 1 AS is_obs
           FROM observations WHERE deleted_at IS NULL"
    ));
    f.push(&mut qb, &OBS_YEAR, "");
    qb.push(format!(
        " UNION ALL
           SELECT v.author_id, substr({visit}, 1, 10), 0
           FROM nest_visits v JOIN nests n ON n.id = v.nest_id
           WHERE v.deleted_at IS NULL AND n.deleted_at IS NULL"
    ));
    f.push(&mut qb, &visit_year, "n.");
    qb.push(")");
    let (observers, observer_days, observations, visits): (i64, i64, i64, i64) =
        qb.build_query_as().fetch_one(pool).await?;

    let rows: Vec<Value> = months
        .into_iter()
        .filter(|(m, ..)| (1..=12).contains(m))
        .map(|(m, observers, observer_days, observations, visits)| {
            effort_row(
                Some(m),
                &EffortAgg {
                    observers,
                    observer_days,
                    observations,
                    visits,
                },
            )
        })
        .collect();
    Ok(json!({
        "months": rows,
        "totals": effort_row(None, &EffortAgg { observers, observer_days, observations, visits }),
    }))
}

const FIELD_DAY_AGG: &str = "COUNT(*) AS days,
    COALESCE(SUM(CASE WHEN f.mode = 'carpool_passenger' THEN 0 ELSE f.km END), 0) AS km,
    COALESCE(SUM(f.duration_min), 0) AS minutes,
    COUNT(DISTINCT CASE WHEN f.staff = 0 THEN f.author_id END) AS volunteers,
    COUNT(DISTINCT CASE WHEN f.staff = 1 THEN f.author_id END) AS employees,
    COALESCE(SUM(f.staff = 0), 0) AS volunteer_days,
    COALESCE(SUM(f.staff = 1), 0) AS employee_days";

fn field_day_row(row: &sqlx::sqlite::SqliteRow, grouped: bool) -> Value {
    use sqlx::Row;
    let minutes: i64 = row.get("minutes");
    let hours = minutes as f64 / 60.0;
    json!({
        "year": if grouped { row.get::<Option<i64>, _>("year") } else { None },
        "sector_id": if grouped { row.get::<Option<String>, _>("sector_id") } else { None },
        "sector_name": if grouped { row.get::<Option<String>, _>("sector_name") } else { None },
        "days": row.get::<i64, _>("days"),
        "km": row.get::<i64, _>("km"),
        "hours": round1(hours),
        "volunteers": row.get::<i64, _>("volunteers"),
        "employees": row.get::<i64, _>("employees"),
        "volunteer_days": row.get::<i64, _>("volunteer_days"),
        "employee_days": row.get::<i64, _>("employee_days"),
        "days_8h": round1(hours / 8.0),
    })
}

fn round1(v: f64) -> f64 {
    (v * 10.0).round() / 10.0
}

pub async fn field_days(
    pool: &SqlitePool,
    year: Option<i64>,
    sector_id: Option<String>,
    only_sectors: Option<&[String]>,
) -> Result<Value, sqlx::Error> {
    let scope = |qb: &mut QueryBuilder<Sqlite>| {
        qb.push(" WHERE f.deleted_at IS NULL");
        if let Some(y) = year {
            qb.push(" AND CAST(substr(f.day, 1, 4) AS INTEGER) = ")
                .push_bind(y);
        }
        if let Some(s) = &sector_id {
            qb.push(" AND f.sector_id = ").push_bind(s.clone());
        }
        if let Some(list) = only_sectors {
            if list.is_empty() {
                qb.push(" AND 0");
            } else {
                qb.push(" AND f.sector_id IN (");
                let mut sep = qb.separated(", ");
                for s in list {
                    sep.push_bind(s.clone());
                }
                qb.push(")");
            }
        }
    };
    let mut qb = QueryBuilder::<Sqlite>::new(format!(
        "SELECT CAST(substr(f.day, 1, 4) AS INTEGER) AS year, f.sector_id AS sector_id, s.name AS sector_name, {FIELD_DAY_AGG}
         FROM field_days f LEFT JOIN sectors s ON s.id = f.sector_id"
    ));
    scope(&mut qb);
    qb.push(" GROUP BY year, f.sector_id ORDER BY year DESC, s.name IS NULL, s.name, f.sector_id");
    let rows = qb.build().fetch_all(pool).await?;
    let mut qb = QueryBuilder::<Sqlite>::new(format!("SELECT {FIELD_DAY_AGG} FROM field_days f"));
    scope(&mut qb);
    let total = qb.build().fetch_one(pool).await?;
    Ok(json!({
        "rows": rows.iter().map(|r| field_day_row(r, true)).collect::<Vec<_>>(),
        "totals": field_day_row(&total, false),
    }))
}
