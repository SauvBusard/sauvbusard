use super::actor::Actor;
use super::spec::Obj;
use crate::geo::blur;
use serde_json::Value;

fn num(m: &Obj, k: &str) -> f64 {
    m.get(k).and_then(Value::as_f64).unwrap_or(0.0)
}

fn int(m: &Obj, k: &str) -> Option<i64> {
    m.get(k).and_then(Value::as_i64)
}

fn str_of<'a>(m: &'a Obj, k: &str) -> Option<&'a str> {
    m.get(k).and_then(Value::as_str)
}

fn blur_coords(m: &mut Obj, grid_m: f64) {
    let (lat, lon) = blur(num(m, "lat"), num(m, "lon"), grid_m);
    m.insert("lat".into(), Value::from(lat));
    m.insert("lon".into(), Value::from(lon));
}

pub fn is_sensitive_observation(m: &Obj) -> bool {
    int(m, "breeding_index").unwrap_or(0) >= 3
}

pub fn observation_exact(
    viewer: &Actor,
    breeding_index: i64,
    author: Option<&str>,
    sector: Option<&str>,
) -> bool {
    breeding_index < 3 || viewer.is_author(author) || viewer.privileged_on(sector)
}

pub struct Projection {
    pub exact: bool,
    pub audit: bool,
}

pub fn observation(m: &mut Obj, viewer: &Actor, grid_m: f64) -> Projection {
    let sensitive = is_sensitive_observation(m);
    let author = str_of(m, "author_id").map(str::to_owned);
    let sector = str_of(m, "sector_id").map(str::to_owned);
    let is_author = viewer.is_author(author.as_deref());
    let exact = observation_exact(
        viewer,
        int(m, "breeding_index").unwrap_or(0),
        author.as_deref(),
        sector.as_deref(),
    );
    if !exact {
        blur_coords(m, grid_m);
        m.insert("notes".into(), Value::String(String::new()));
    }
    m.insert("sensitive".into(), Value::Bool(sensitive));
    m.insert(
        "location_precision".into(),
        Value::from(if exact { "exact" } else { "blurred" }),
    );
    Projection {
        exact,
        audit: sensitive && exact && !is_author,
    }
}

pub const NEST_LOCATING: [&str; 6] = [
    "commune_insee",
    "lieu_dit",
    "local_code",
    "national_code",
    "remarks",
    "failure_cause",
];

pub fn nest(m: &mut Obj, viewer: &Actor, grid_m: f64) -> Projection {
    let author = str_of(m, "author_id").map(str::to_owned);
    let sector = str_of(m, "sector_id").map(str::to_owned);
    let is_author = viewer.is_author(author.as_deref());
    let exact = is_author || viewer.privileged_on(sector.as_deref());
    if !exact {
        blur_coords(m, grid_m);
        for k in NEST_LOCATING {
            m.insert(k.into(), Value::Null);
        }
        m.insert("farmer_contact".into(), Value::Null);
    }
    m.insert(
        "location_precision".into(),
        Value::from(if exact { "exact" } else { "blurred" }),
    );
    let before = int(m, "fledged_before_harvest");
    let after = int(m, "fledged_after_harvest");
    let total = if before.is_none() && after.is_none() {
        None
    } else {
        Some(before.unwrap_or(0) + after.unwrap_or(0))
    };
    m.insert(
        "fledged_total".into(),
        total.map_or(Value::Null, Value::from),
    );
    let moves: i64 = m
        .get("protection_moves")
        .and_then(Value::as_array)
        .map(|a| a.iter().filter_map(Value::as_i64).sum())
        .unwrap_or(0);
    m.insert("protection_moves_total_m".into(), Value::from(moves));
    Projection {
        exact,
        audit: exact && !is_author,
    }
}
