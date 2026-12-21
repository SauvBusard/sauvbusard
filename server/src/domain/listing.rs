use super::actor::{Actor, Role};
use super::lookups::Lookups;
use super::reference::{round3, wilson};
use super::{nests, observations, store};
use crate::app::AppState;
use crate::error::{ApiError, ApiResult};
use crate::moderation::REVIEW_THRESHOLD;
use crate::routes::util::{decode_cursor, encode_cursor};
use serde_json::{Map, Value, json};
use sqlx::sqlite::SqliteRow;
use sqlx::{QueryBuilder, Row, Sqlite, SqliteConnection};
use std::collections::HashMap;

pub const FULL_LIMIT: i64 = 500;
pub const SUMMARY_LIMIT: i64 = 5000;

#[derive(Clone, Copy)]
pub enum Col {
    Text(&'static str),
    Num(&'static str),
    Author,
    NationalCode,
    Fledged,
    Score,
}

#[derive(Clone, Copy)]
pub struct Sort {
    pub col: Col,
    pub desc: bool,
}

pub const OBS_SORTS: &[(&str, Col)] = &[
    ("observed_at", Col::Text("o.observed_at")),
    ("updated_at", Col::Text("o.updated_at")),
    ("species", Col::Text("o.species")),
    ("breeding_index", Col::Num("o.breeding_index")),
    ("count", Col::Num("o.count")),
    ("score", Col::Score),
    ("author", Col::Author),
    ("departement", Col::Text("o.departement_code")),
];

pub const NEST_SORTS: &[(&str, Col)] = &[
    ("updated_at", Col::Text("n.updated_at")),
    ("national_code", Col::NationalCode),
    ("species", Col::Text("n.species")),
    ("status", Col::Text("n.status")),
    ("nest_found_on", Col::Text("n.nest_found_on")),
    ("fledging_on", Col::Text("n.fledging_on")),
    ("fledged_total", Col::Fledged),
    ("departement", Col::Text("n.departement_code")),
];

pub fn parse_sort(raw: Option<&str>, table: &[(&str, Col)], default: &str) -> ApiResult<Sort> {
    let raw = raw.unwrap_or(default);
    let (desc, name) = match raw.strip_prefix('-') {
        Some(n) => (true, n),
        None => (false, raw),
    };
    table
        .iter()
        .find(|(k, _)| *k == name)
        .map(|(_, col)| Sort { col: *col, desc })
        .ok_or_else(|| ApiError::invalid("sort", "unknown sort key"))
}

fn numeric(col: Col) -> bool {
    matches!(col, Col::Num(_) | Col::Fledged)
}

fn push_privileged(qb: &mut QueryBuilder<Sqlite>, a: &str, viewer: &Actor) {
    if viewer.admin_session() {
        qb.push("1 = 1");
        return;
    }
    qb.push(format!("({a}.author_id = "))
        .push_bind(viewer.id.clone());
    if viewer.role == Role::Coordinator && !viewer.sectors.is_empty() {
        qb.push(format!(" OR {a}.sector_id IN ("));
        let mut sep = qb.separated(", ");
        for s in &viewer.sectors {
            sep.push_bind(s.clone());
        }
        qb.push(")");
    }
    qb.push(")");
}

pub fn push_nest_exact(qb: &mut QueryBuilder<Sqlite>, viewer: &Actor) {
    push_privileged(qb, "n", viewer);
}

pub fn push_obs_exact(qb: &mut QueryBuilder<Sqlite>, viewer: &Actor) {
    qb.push("(o.breeding_index < 3 OR ");
    push_privileged(qb, "o", viewer);
    qb.push(")");
}

fn push_col(qb: &mut QueryBuilder<Sqlite>, col: Col, viewer: &Actor) {
    match col {
        Col::Text(c) => {
            qb.push(format!("COALESCE({c}, '')"));
        }
        Col::Num(c) => {
            qb.push(format!("COALESCE({c}, -1)"));
        }
        Col::Author => {
            qb.push("(CASE WHEN EXISTS (SELECT 1 FROM user_blocks b WHERE b.blocker_id = ")
                .push_bind(viewer.id.clone())
                .push(
                    " AND b.blocked_id = o.author_id) THEN '' ELSE lower(COALESCE(CASE WHEN u.deletion_due_at IS NULL THEN u.pseudonym END, '')) END)",
                );
        }
        Col::NationalCode => {
            qb.push("(CASE WHEN ");
            push_nest_exact(qb, viewer);
            qb.push(" THEN COALESCE(n.national_code, '') ELSE '' END)");
        }
        Col::Fledged => {
            qb.push("(CASE WHEN n.fledged_before_harvest IS NULL AND n.fledged_after_harvest IS NULL THEN -1 ELSE COALESCE(n.fledged_before_harvest, 0) + COALESCE(n.fledged_after_harvest, 0) END)");
        }
        Col::Score => {
            qb.push("0");
        }
    }
}

pub struct Entity {
    pub columns: &'static str,
    pub from: &'static str,
    pub alias: &'static str,
    pub table: &'static str,
}

pub const OBSERVATIONS: Entity = Entity {
    columns: observations::COLUMNS,
    from: observations::FROM,
    alias: "o",
    table: "observations",
};

pub const NESTS: Entity = Entity {
    columns: nests::COLUMNS,
    from: nests::FROM,
    alias: "n",
    table: "nests",
};

type Filters<'f> = &'f (dyn Fn(&mut QueryBuilder<Sqlite>) + Sync);

pub struct Window {
    pub sort: Sort,
    pub cursor: Option<(String, String)>,
    pub limit: i64,
    pub include_total: bool,
}

pub struct Fetched {
    pub rows: Vec<SqliteRow>,
    pub next: Option<(String, String)>,
    pub total: Option<i64>,
}

pub fn read_cursor(raw: Option<&String>, col: Col) -> ApiResult<Option<(String, String)>> {
    let Some(raw) = raw else { return Ok(None) };
    let mut parts = decode_cursor(raw, 2)?;
    let id = parts.pop().unwrap_or_default();
    let key = parts.pop().unwrap_or_default();
    let ok = match col {
        Col::Score => key.parse::<f64>().is_ok(),
        c if numeric(c) => key.parse::<i64>().is_ok(),
        _ => true,
    };
    if !ok {
        return Err(ApiError::invalid("cursor", "invalid cursor"));
    }
    Ok(Some((key, id)))
}

async fn count_rows(
    conn: &mut SqliteConnection,
    ent: &Entity,
    filters: Filters<'_>,
) -> ApiResult<i64> {
    let mut qb = QueryBuilder::<Sqlite>::new(format!(
        "SELECT COUNT(*) FROM {} {} WHERE {}.deleted_at IS NULL",
        ent.table, ent.alias, ent.alias
    ));
    filters(&mut qb);
    Ok(qb.build_query_scalar::<i64>().fetch_one(&mut *conn).await?)
}

pub async fn fetch(
    conn: &mut SqliteConnection,
    ent: &Entity,
    viewer: &Actor,
    win: &Window,
    filters: Filters<'_>,
) -> ApiResult<Fetched> {
    let total = if win.include_total {
        Some(count_rows(conn, ent, filters).await?)
    } else {
        None
    };
    let a = ent.alias;
    let mut qb = QueryBuilder::<Sqlite>::new(ent.columns);
    qb.push(", ");
    push_col(&mut qb, win.sort.col, viewer);
    qb.push(" AS sort_key");
    qb.push(ent.from);
    qb.push(format!(" WHERE {a}.deleted_at IS NULL"));
    filters(&mut qb);
    let dir = if win.sort.desc { "DESC" } else { "ASC" };
    if let Some((key, id)) = &win.cursor {
        qb.push(" AND (");
        push_col(&mut qb, win.sort.col, viewer);
        qb.push(format!(
            ", {a}.id) {} (",
            if win.sort.desc { "<" } else { ">" }
        ));
        if numeric(win.sort.col) {
            qb.push_bind(key.parse::<i64>().unwrap_or(0));
        } else {
            qb.push_bind(key.clone());
        }
        qb.push(", ").push_bind(id.clone()).push(")");
    }
    qb.push(" ORDER BY sort_key ").push(dir);
    qb.push(format!(", {a}.id {dir} LIMIT "))
        .push_bind(win.limit + 1);
    let rows = qb.build().fetch_all(&mut *conn).await?;
    let more = rows.len() as i64 > win.limit;
    let rows: Vec<SqliteRow> = rows.into_iter().take(win.limit as usize).collect();
    let next = match (more, rows.last()) {
        (true, Some(last)) => {
            let key = if numeric(win.sort.col) {
                last.get::<i64, _>("sort_key").to_string()
            } else {
                last.get::<String, _>("sort_key")
            };
            Some((key, last.get::<String, _>("id")))
        }
        _ => None,
    };
    Ok(Fetched { rows, next, total })
}

fn like_escape(s: &str) -> String {
    s.replace('\\', "\\\\")
        .replace('%', "\\%")
        .replace('_', "\\_")
}

pub fn prefix(s: &str) -> String {
    format!("{}%", like_escape(s))
}

pub fn contains(s: &str) -> String {
    format!("%{}%", like_escape(s))
}

fn push_in(qb: &mut QueryBuilder<Sqlite>, column: &str, list: &[String]) {
    if list.is_empty() {
        return;
    }
    qb.push(format!(" AND {column} IN ("));
    let mut sep = qb.separated(", ");
    for s in list {
        sep.push_bind(s.clone());
    }
    qb.push(")");
}

fn push_not_blocked(qb: &mut QueryBuilder<Sqlite>, a: &str, viewer: &Actor) {
    qb.push(" AND NOT EXISTS (SELECT 1 FROM user_blocks b WHERE b.blocker_id = ")
        .push_bind(viewer.id.clone())
        .push(format!(" AND b.blocked_id = {a}.author_id)"));
}

fn push_bbox(
    qb: &mut QueryBuilder<Sqlite>,
    a: &str,
    bbox: Option<(f64, f64, f64, f64)>,
    exact: &dyn Fn(&mut QueryBuilder<Sqlite>),
) {
    let Some((w, s, e, n)) = bbox else { return };
    for (axis, lo, hi) in [("lon", w, e), ("lat", s, n)] {
        qb.push(" AND (CASE WHEN ");
        exact(qb);
        qb.push(format!(
            " THEN {a}.{axis} ELSE {a}.blur_{axis} END) BETWEEN "
        ))
        .push_bind(lo)
        .push(" AND ")
        .push_bind(hi);
    }
}

#[derive(Default)]
pub struct ObsFilter {
    pub bbox: Option<(f64, f64, f64, f64)>,
    pub species: Vec<String>,
    pub from: Option<String>,
    pub to: Option<String>,
    pub breeding_min: Option<i64>,
    pub breeding_max: Option<i64>,
    pub author_id: Option<String>,
    pub mine: bool,
    pub sector_id: Option<String>,
    pub year: Option<i64>,
    pub region: Option<String>,
    pub departement: Option<String>,
    pub sexes: Vec<String>,
    pub tag_statuses: Vec<String>,
    pub tag: Option<String>,
    pub has_media: Option<bool>,
    pub nest_id: Option<String>,
}

fn push_visible_media(qb: &mut QueryBuilder<Sqlite>, viewer: &Actor, table: &str, kind: &str) {
    qb.push(format!(
        "EXISTS (SELECT 1 FROM {table} m WHERE m.observation_id = o.id AND m.deleted_at IS NULL"
    ));
    if table == "videos" {
        qb.push(" AND (m.status = 'ready' OR m.author_id = ")
            .push_bind(viewer.id.clone())
            .push(")");
    }
    qb.push(" AND NOT EXISTS (SELECT 1 FROM user_blocks b WHERE b.blocker_id = ")
        .push_bind(viewer.id.clone())
        .push(" AND (b.blocked_id = m.author_id OR b.blocked_id = o.author_id))");
    if !viewer.is_admin() {
        qb.push(" AND (m.author_id = ")
            .push_bind(viewer.id.clone())
            .push(
                " OR (SELECT COUNT(DISTINCT r.reporter_id) FROM reports r JOIN users ru ON ru.id = r.reporter_id AND ru.status = 'active' WHERE r.target_type = ",
            )
            .push_bind(kind.to_string())
            .push(" AND r.target_id = m.id AND r.status = 'open') < ")
            .push_bind(REVIEW_THRESHOLD)
            .push(")");
    }
    qb.push(")");
}

fn push_obs_filters(qb: &mut QueryBuilder<Sqlite>, f: &ObsFilter, viewer: &Actor) {
    push_bbox(qb, "o", f.bbox, &|qb| push_obs_exact(qb, viewer));
    push_in(qb, "o.species", &f.species);
    push_in(qb, "o.sex", &f.sexes);
    push_in(qb, "o.tag_status", &f.tag_statuses);
    if let Some(v) = &f.from {
        qb.push(" AND o.observed_at >= ").push_bind(v.clone());
    }
    if let Some(v) = &f.to {
        qb.push(" AND o.observed_at < ").push_bind(v.clone());
    }
    if let Some(v) = f.breeding_min {
        qb.push(" AND o.breeding_index >= ").push_bind(v);
    }
    if let Some(v) = f.breeding_max {
        qb.push(" AND o.breeding_index <= ").push_bind(v);
    }
    if f.mine {
        qb.push(" AND o.author_id = ").push_bind(viewer.id.clone());
    }
    for (column, value) in [
        ("o.author_id", &f.author_id),
        ("o.sector_id", &f.sector_id),
        ("o.region_code", &f.region),
        ("o.departement_code", &f.departement),
        ("o.nest_id", &f.nest_id),
    ] {
        if let Some(v) = value {
            qb.push(format!(" AND {column} = ")).push_bind(v.clone());
        }
    }
    if f.author_id.is_some() {
        push_not_blocked(qb, "o", viewer);
    }
    if let Some(y) = f.year {
        qb.push(" AND substr(o.observed_at, 1, 4) = ")
            .push_bind(format!("{y:04}"));
    }
    if let Some(t) = &f.tag {
        let p = prefix(t);
        qb.push(" AND (o.wing_tag_code LIKE ")
            .push_bind(p.clone())
            .push(" ESCAPE '\\' OR o.ring_number LIKE ")
            .push_bind(p)
            .push(" ESCAPE '\\')");
    }
    if let Some(want) = f.has_media {
        qb.push(if want { " AND (" } else { " AND NOT (" });
        push_visible_media(qb, viewer, "photos", "photo");
        qb.push(" OR ");
        push_visible_media(qb, viewer, "videos", "video");
        qb.push(")");
    }
}

pub struct ObsQuery {
    pub filter: ObsFilter,
    pub window: Window,
    pub summary: bool,
}

pub struct NestQuery {
    pub filter: NestFilter,
    pub window: Window,
    pub summary: bool,
}

#[derive(Default)]
pub struct NestFilter {
    pub bbox: Option<(f64, f64, f64, f64)>,
    pub species: Vec<String>,
    pub statuses: Vec<String>,
    pub year: Option<i64>,
    pub sector_id: Option<String>,
    pub mine: bool,
    pub region: Option<String>,
    pub departement: Option<String>,
    pub author_id: Option<String>,
    pub habitats: Vec<String>,
    pub protections: Vec<String>,
    pub agreements: Vec<String>,
    pub tag: Option<String>,
    pub q: Option<String>,
}

fn push_nest_filters(qb: &mut QueryBuilder<Sqlite>, f: &NestFilter, viewer: &Actor) {
    push_bbox(qb, "n", f.bbox, &|qb| push_nest_exact(qb, viewer));
    push_in(qb, "n.species", &f.species);
    push_in(qb, "n.status", &f.statuses);
    push_in(qb, "n.habitat", &f.habitats);
    push_in(qb, "n.protection_method", &f.protections);
    push_in(qb, "n.farmer_agreement", &f.agreements);
    if let Some(y) = f.year {
        qb.push(" AND n.season_year = ").push_bind(y);
    }
    if f.mine {
        qb.push(" AND n.author_id = ").push_bind(viewer.id.clone());
    }
    for (column, value) in [
        ("n.author_id", &f.author_id),
        ("n.sector_id", &f.sector_id),
        ("n.region_code", &f.region),
        ("n.departement_code", &f.departement),
    ] {
        if let Some(v) = value {
            qb.push(format!(" AND {column} = ")).push_bind(v.clone());
        }
    }
    if f.author_id.is_some() {
        push_not_blocked(qb, "n", viewer);
    }
    if let Some(t) = &f.tag {
        qb.push(" AND (");
        let p = prefix(t);
        for (i, c) in [
            "male_tag_code",
            "male_ring",
            "female_tag_code",
            "female_ring",
        ]
        .iter()
        .enumerate()
        {
            if i > 0 {
                qb.push(" OR ");
            }
            qb.push(format!("n.{c} LIKE "))
                .push_bind(p.clone())
                .push(" ESCAPE '\\'");
        }
        qb.push(")");
    }
    if let Some(q) = &f.q {
        qb.push(" AND ");
        push_nest_exact(qb, viewer);
        qb.push(" AND (");
        let p = contains(q);
        for (i, c) in ["national_code", "local_code", "lieu_dit", "commune_insee"]
            .iter()
            .enumerate()
        {
            if i > 0 {
                qb.push(" OR ");
            }
            qb.push(format!("n.{c} LIKE "))
                .push_bind(p.clone())
                .push(" ESCAPE '\\'");
        }
        qb.push(")");
    }
}

const OBS_SUMMARY: &[&str] = &[
    "id",
    "observed_at",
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
    "sensitive",
    "departement_code",
    "sector_id",
    "nest_id",
    "author_id",
    "author_pseudonym",
    "author_hidden",
    "under_review",
    "votes_up",
    "votes_down",
    "score",
    "updated_at",
];

const NEST_SUMMARY: &[&str] = &[
    "id",
    "species",
    "season_year",
    "sheet_type",
    "nest_type",
    "status",
    "lat",
    "lon",
    "location_precision",
    "national_code",
    "local_code",
    "commune_insee",
    "lieu_dit",
    "departement_code",
    "sector_id",
    "habitat",
    "protection_method",
    "farmer_agreement",
    "eggs_count",
    "chicks_max",
    "fledged_total",
    "nest_found_on",
    "fledging_on",
    "harvest_on",
    "author_id",
    "author_pseudonym",
    "author_hidden",
    "under_review",
    "updated_at",
];

fn pick(v: &Value, keys: &[&str]) -> Map<String, Value> {
    keys.iter()
        .map(|k| ((*k).to_string(), v.get(*k).cloned().unwrap_or(Value::Null)))
        .collect()
}

fn len_of(v: &Value, key: &str) -> usize {
    v.get(key).and_then(Value::as_array).map_or(0, Vec::len)
}

pub fn observation_summary(v: &Value) -> Value {
    let mut m = pick(v, OBS_SUMMARY);
    m.insert("photo_count".into(), len_of(v, "photos").into());
    m.insert("video_count".into(), len_of(v, "videos").into());
    Value::Object(m)
}

fn nest_summary(
    viewer: &Actor,
    grid_m: f64,
    lk: &Lookups,
    visits: &HashMap<String, (i64, Option<String>)>,
    row: &SqliteRow,
) -> Value {
    let (mut v, _) = nests::view_row(row, viewer, grid_m, lk);
    let id = row.get::<String, _>("id");
    let o = v.as_object_mut().expect("object");
    o.insert("photos".into(), Value::Array(lk.photos(&id)));
    o.insert("videos".into(), Value::Array(lk.videos(&id)));
    crate::moderation::shape::nest(lk, viewer, o);
    let (count, last) = visits.get(&id).cloned().unwrap_or((0, None));
    let mut m = pick(&v, NEST_SUMMARY);
    m.insert("visit_count".into(), count.into());
    m.insert(
        "last_visit_at".into(),
        last.map_or(Value::Null, Value::from),
    );
    m.insert("photo_count".into(), len_of(&v, "photos").into());
    m.insert("video_count".into(), len_of(&v, "videos").into());
    Value::Object(m)
}

async fn visit_stats(
    conn: &mut SqliteConnection,
    rows: &[SqliteRow],
) -> ApiResult<HashMap<String, (i64, Option<String>)>> {
    let ids: Vec<String> = rows.iter().map(|r| r.get("id")).collect();
    let stats: Vec<(String, i64, Option<String>)> = sqlx::query_as(
        "SELECT nest_id, COUNT(*), MAX(visited_at) FROM nest_visits WHERE nest_id IN (SELECT value FROM json_each(?)) AND deleted_at IS NULL GROUP BY nest_id",
    )
    .bind(serde_json::to_string(&ids).expect("serialize ids"))
    .fetch_all(&mut *conn)
    .await?;
    Ok(stats
        .into_iter()
        .map(|(id, n, last)| (id, (n, last)))
        .collect())
}

fn page(items: Vec<Value>, next: Option<(String, String)>, total: Option<i64>) -> Value {
    let mut body = json!({
        "items": items,
        "next_cursor": next.map(|(k, id)| encode_cursor(&[&k, &id])),
    });
    if let Some(t) = total {
        body["total"] = t.into();
    }
    body
}

pub async fn list_nests(state: &AppState, viewer: &Actor, q: NestQuery) -> ApiResult<Value> {
    let mut conn = state.pool.acquire().await?;
    let filters = |qb: &mut QueryBuilder<Sqlite>| push_nest_filters(qb, &q.filter, viewer);
    let fetched = fetch(&mut conn, &NESTS, viewer, &q.window, &filters).await?;
    let grid = state.blur_grid();
    let lk = nests::lookups(&mut conn, viewer, &state.signer, &fetched.rows).await?;
    let items = if q.summary {
        let visits = visit_stats(&mut conn, &fetched.rows).await?;
        fetched
            .rows
            .iter()
            .map(|row| nest_summary(viewer, grid, &lk, &visits, row))
            .collect()
    } else {
        fetched
            .rows
            .iter()
            .map(|row| nests::view_row(row, viewer, grid, &lk).0)
            .collect()
    };
    lk.flush(&mut conn, viewer).await?;
    Ok(page(items, fetched.next, fetched.total))
}

pub async fn list_observations(state: &AppState, viewer: &Actor, q: ObsQuery) -> ApiResult<Value> {
    let mut conn = state.pool.acquire().await?;
    let filters = |qb: &mut QueryBuilder<Sqlite>| push_obs_filters(qb, &q.filter, viewer);
    let fetched = if matches!(q.window.sort.col, Col::Score) {
        fetch_by_score(&mut conn, &q.window, &filters).await?
    } else {
        fetch(&mut conn, &OBSERVATIONS, viewer, &q.window, &filters).await?
    };
    let full = observations::view_rows(
        &mut conn,
        &fetched.rows,
        viewer,
        state.blur_grid(),
        false,
        &state.signer,
    )
    .await?;
    let items = if q.summary {
        full.iter().map(observation_summary).collect()
    } else {
        full
    };
    Ok(page(items, fetched.next, fetched.total))
}

async fn fetch_by_score(
    conn: &mut SqliteConnection,
    win: &Window,
    filters: Filters<'_>,
) -> ApiResult<Fetched> {
    let (pre, post) = store::ELIGIBLE_USER.split_once('?').expect("placeholder");
    let mut qb = QueryBuilder::<Sqlite>::new(format!(
        "WITH eligible AS (SELECT u.id FROM users u WHERE {pre}"
    ));
    qb.push_bind(store::eligibility_cutoff());
    qb.push(format!(
        "{post}), tally AS (SELECT v.observation_id AS id, SUM(CASE WHEN v.value = 1 THEN 1 ELSE 0 END) AS up, SUM(CASE WHEN v.value = -1 THEN 1 ELSE 0 END) AS down FROM votes v JOIN eligible e ON e.id = v.voter_id GROUP BY v.observation_id) SELECT o.id AS id, COALESCE(t.up, 0) AS up, COALESCE(t.down, 0) AS down FROM observations o LEFT JOIN tally t ON t.id = o.id WHERE o.deleted_at IS NULL"
    ));
    filters(&mut qb);
    let scored = qb.build().fetch_all(&mut *conn).await?;
    let total = scored.len() as i64;
    let mut ranked: Vec<(f64, String)> = scored
        .iter()
        .map(|r| {
            (
                round3(wilson(r.get("up"), r.get("down"))),
                r.get::<String, _>("id"),
            )
        })
        .collect();
    ranked.sort_by(|a, b| {
        a.0.partial_cmp(&b.0)
            .unwrap_or(std::cmp::Ordering::Equal)
            .then_with(|| a.1.cmp(&b.1))
    });
    if win.sort.desc {
        ranked.reverse();
    }
    if let Some((key, id)) = &win.cursor {
        let key: f64 = key.parse().unwrap_or(0.0);
        ranked.retain(|(s, i)| {
            let order = s
                .partial_cmp(&key)
                .unwrap_or(std::cmp::Ordering::Equal)
                .then_with(|| i.as_str().cmp(id.as_str()));
            if win.sort.desc {
                order.is_lt()
            } else {
                order.is_gt()
            }
        });
    }
    let more = ranked.len() as i64 > win.limit;
    ranked.truncate(win.limit as usize);
    let next = match (more, ranked.last()) {
        (true, Some((s, id))) => Some((format!("{s:.3}"), id.clone())),
        _ => None,
    };
    let ids: Vec<&String> = ranked.iter().map(|(_, id)| id).collect();
    let mut by_id: HashMap<String, SqliteRow> = sqlx::query(sqlx::AssertSqlSafe(format!(
        "{} WHERE o.id IN (SELECT value FROM json_each(?))",
        observations::SELECT
    )))
    .bind(serde_json::to_string(&ids).expect("serialize ids"))
    .fetch_all(&mut *conn)
    .await?
    .into_iter()
    .map(|r| (r.get::<String, _>("id"), r))
    .collect();
    let rows: Vec<SqliteRow> = ranked
        .iter()
        .filter_map(|(_, id)| by_id.remove(id))
        .collect();
    Ok(Fetched {
        rows,
        next,
        total: win.include_total.then_some(total),
    })
}
