use super::reference::*;
use super::time;
use crate::error::FieldError;
use serde_json::{Map, Value};
use sqlx::sqlite::{Sqlite, SqliteRow};
use sqlx::{Row, TypeInfo, ValueRef};

pub enum Ty {
    Str(usize),
    Enum(Codes),
    Int(i64, i64),
    Real(f64, f64),
    Bool,
    Date,
    Ts,
    Id,
    Insee,
    Moves,
}

pub struct Field {
    pub name: &'static str,
    pub ty: Ty,
    pub required: bool,
}

pub const fn req(name: &'static str, ty: Ty) -> Field {
    Field {
        name,
        ty,
        required: true,
    }
}

pub const fn opt(name: &'static str, ty: Ty) -> Field {
    Field {
        name,
        ty,
        required: false,
    }
}

pub type Obj = Map<String, Value>;

fn check(ty: &Ty, v: &Value) -> Result<Value, (Option<usize>, String)> {
    let err = |m: &str| Err((None, m.to_string()));
    match ty {
        Ty::Str(max) => match v.as_str() {
            Some(s) if s.chars().count() <= *max => Ok(v.clone()),
            Some(_) => err(&format!("at most {max} characters")),
            None => err("must be a string"),
        },
        Ty::Enum(codes) => match v.as_str() {
            Some(s) if codes.iter().any(|(c, _)| *c == s) => Ok(v.clone()),
            Some(_) => err("unknown code"),
            None => err("must be a string"),
        },
        Ty::Int(min, max) => match v.as_i64() {
            Some(n) if n >= *min && n <= *max => Ok(Value::from(n)),
            Some(_) => err(&format!("must be between {min} and {max}")),
            None => err("must be an integer"),
        },
        Ty::Real(min, max) => match v.as_f64() {
            Some(n) if n.is_finite() && n >= *min && n <= *max => Ok(Value::from(n)),
            Some(_) => err(&format!("must be between {min} and {max}")),
            None => err("must be a number"),
        },
        Ty::Bool => match v.as_bool() {
            Some(_) => Ok(v.clone()),
            None => err("must be a boolean"),
        },
        Ty::Date => match v.as_str() {
            Some(s) if time::valid_date(s) => Ok(v.clone()),
            _ => err("must be a date YYYY-MM-DD"),
        },
        Ty::Ts => match v.as_str().and_then(time::normalize) {
            Some(s) => Ok(Value::String(s)),
            None => err("must be an RFC 3339 timestamp"),
        },
        Ty::Id => match v.as_str() {
            Some(s) if valid_id(s) => Ok(v.clone()),
            _ => err("must be a lowercase UUID"),
        },
        Ty::Insee => match v.as_str() {
            Some(s) if valid_insee(s) => Ok(v.clone()),
            _ => err("must be a 5-character INSEE commune code"),
        },
        Ty::Moves => match v.as_array() {
            Some(a) if a.len() <= 6 => {
                for (i, x) in a.iter().enumerate() {
                    if !x.as_i64().is_some_and(|n| n >= 0) {
                        return Err((Some(i), "must be a non-negative integer".into()));
                    }
                }
                Ok(v.clone())
            }
            Some(_) => err("at most 6 items"),
            None => err("must be an array"),
        },
    }
}

pub fn valid_id(s: &str) -> bool {
    s.len() == 36 && uuid::Uuid::parse_str(s).is_ok() && s == s.to_lowercase()
}

pub fn valid_insee(s: &str) -> bool {
    let b = s.as_bytes();
    b.len() == 5
        && b[0].is_ascii_digit()
        && (b[1].is_ascii_digit() || b[1] == b'A' || b[1] == b'B')
        && b[2..].iter().all(u8::is_ascii_digit)
}

pub fn validate(fields: &[&Field], input: &Obj, errors: &mut Vec<FieldError>) -> Obj {
    let mut out = Obj::new();
    for f in fields {
        match input.get(f.name) {
            None | Some(Value::Null) => {
                if f.required {
                    errors.push(FieldError::new(f.name, "required"));
                }
                out.insert(f.name.into(), Value::Null);
            }
            Some(v) => match check(&f.ty, v) {
                Ok(v) => {
                    out.insert(f.name.into(), v);
                }
                Err((idx, msg)) => {
                    let field = match idx {
                        Some(i) => format!("{}.{}", f.name, i),
                        None => f.name.to_string(),
                    };
                    errors.push(FieldError::new(field, msg));
                    out.insert(f.name.into(), Value::Null);
                }
            },
        }
    }
    out
}

pub type Query<'q> = sqlx::query::Query<'q, Sqlite, sqlx::sqlite::SqliteArguments>;

pub fn bind_json<'q>(q: Query<'q>, v: &Value) -> Query<'q> {
    match v {
        Value::Null => q.bind(None::<String>),
        Value::Bool(b) => q.bind(*b as i64),
        Value::Number(n) => match n.as_i64() {
            Some(i) => q.bind(i),
            None => q.bind(n.as_f64().unwrap_or(0.0)),
        },
        Value::String(s) => q.bind(s.clone()),
        other => q.bind(other.to_string()),
    }
}

fn cell(row: &SqliteRow, name: &str) -> Value {
    let Ok(raw) = row.try_get_raw(name) else {
        return Value::Null;
    };
    if raw.is_null() {
        return Value::Null;
    }
    let ty = raw.type_info().name().to_string();
    match ty.as_str() {
        "INTEGER" => row
            .try_get_unchecked::<i64, _>(name)
            .map(Value::from)
            .unwrap_or(Value::Null),
        "REAL" => row
            .try_get_unchecked::<f64, _>(name)
            .map(Value::from)
            .unwrap_or(Value::Null),
        "TEXT" => row
            .try_get_unchecked::<String, _>(name)
            .map(Value::from)
            .unwrap_or(Value::Null),
        _ => Value::Null,
    }
}

pub fn row_json(row: &SqliteRow, fields: &[&Field], server_cols: &[&str]) -> Obj {
    let mut out = Obj::new();
    for f in fields {
        let v = cell(row, f.name);
        let v = match (&f.ty, v) {
            (Ty::Bool, Value::Number(n)) => Value::Bool(n.as_i64().unwrap_or(0) != 0),
            (Ty::Moves, Value::String(s)) => {
                serde_json::from_str(&s).unwrap_or(Value::Array(vec![]))
            }
            (_, v) => v,
        };
        out.insert(f.name.into(), v);
    }
    for c in server_cols {
        out.insert((*c).into(), cell(row, c));
    }
    out
}

pub async fn upsert(
    conn: &mut sqlx::SqliteConnection,
    table: &str,
    vals: &Obj,
    keep_on_update: &[&str],
) -> Result<(), sqlx::Error> {
    let cols: Vec<&String> = vals.keys().collect();
    let placeholders = vec!["?"; cols.len()].join(",");
    let updates: Vec<String> = cols
        .iter()
        .filter(|c| !keep_on_update.contains(&c.as_str()))
        .map(|c| format!("{c}=excluded.{c}"))
        .collect();
    let sql = format!(
        "INSERT INTO {table} ({}) VALUES ({placeholders}) ON CONFLICT(id) DO UPDATE SET {}",
        cols.iter()
            .map(|c| c.as_str())
            .collect::<Vec<_>>()
            .join(","),
        updates.join(",")
    );
    let mut q = sqlx::query(sqlx::AssertSqlSafe(sql));
    for c in &cols {
        q = bind_json(q, &vals[c.as_str()]);
    }
    q.execute(conn).await?;
    Ok(())
}

pub static META: &[Field] = &[
    req("id", Ty::Id),
    req("created_at", Ty::Ts),
    req("updated_at", Ty::Ts),
    opt("deleted_at", Ty::Ts),
];

pub static OBSERVATION_FIELDS: &[Field] = &[
    req("observed_at", Ty::Ts),
    req("lat", Ty::Real(-90.0, 90.0)),
    req("lon", Ty::Real(-180.0, 180.0)),
    req("location_source", Ty::Enum(LOCATION_SOURCES)),
    opt("gps_accuracy_m", Ty::Real(0.0, 1.0e9)),
    req("species", Ty::Enum(SPECIES)),
    req("sex", Ty::Enum(SEXES)),
    req("breeding_index", Ty::Int(0, 9)),
    req("tag_status", Ty::Enum(TAG_STATUSES)),
    opt("wing_tag_code", Ty::Str(16)),
    opt("ring_number", Ty::Str(32)),
    req("melanistic", Ty::Bool),
    req("count", Ty::Int(1, 999)),
    req("notes", Ty::Str(2000)),
    opt("nest_id", Ty::Id),
];

pub static NEST_FIELDS: &[Field] = &[
    req("species", Ty::Enum(SPECIES)),
    req("season_year", Ty::Int(1990, 2100)),
    req("sheet_type", Ty::Enum(SHEET_TYPES)),
    req("nest_type", Ty::Enum(NEST_TYPES)),
    req("status", Ty::Enum(NEST_STATUSES)),
    opt("local_code", Ty::Str(32)),
    req("lat", Ty::Real(-90.0, 90.0)),
    req("lon", Ty::Real(-180.0, 180.0)),
    opt("commune_insee", Ty::Insee),
    opt("lieu_dit", Ty::Str(128)),
    opt("pair_found_on", Ty::Date),
    opt("nest_found_on", Ty::Date),
    opt("first_visit_on", Ty::Date),
    opt("laying_estimated_on", Ty::Date),
    opt("fledging_on", Ty::Date),
    opt("harvest_on", Ty::Date),
    req("harvest_precision", Ty::Enum(DATE_PRECISIONS)),
    opt("brood_stage_first_visit", Ty::Str(128)),
    req("drone_used", Ty::Bool),
    req("drone_flights", Ty::Int(0, 1_000_000)),
    opt("eggs_count", Ty::Int(0, 1_000_000)),
    opt("laying_code", Ty::Enum(LAYING_CODES)),
    opt("eggs_unhatched", Ty::Int(0, 1_000_000)),
    opt("chicks_max", Ty::Int(0, 1_000_000)),
    opt("chicks_dead_in_nest", Ty::Int(0, 1_000_000)),
    opt("chicks_missing", Ty::Int(0, 1_000_000)),
    opt("chicks_ringed", Ty::Int(0, 1_000_000)),
    opt("fledged_before_harvest", Ty::Int(0, 1_000_000)),
    opt("fledged_after_harvest", Ty::Int(0, 1_000_000)),
    opt("fledged_ringed", Ty::Int(0, 1_000_000)),
    opt("dead_after_fledging", Ty::Int(0, 1_000_000)),
    opt("failure_cause", Ty::Str(256)),
    opt("habitat", Ty::Enum(HABITATS)),
    req("protection_method", Ty::Enum(PROTECTION_METHODS)),
    req("stakes", Ty::Bool),
    opt("protection_installed_on", Ty::Date),
    opt("protection_removed_on", Ty::Date),
    req("protection_moves", Ty::Moves),
    req("male_identity", Ty::Enum(ADULT_IDENTITIES)),
    opt("male_tag_code", Ty::Str(16)),
    opt("male_ring", Ty::Str(32)),
    req("male_melanistic", Ty::Bool),
    req("female_identity", Ty::Enum(ADULT_IDENTITIES)),
    opt("female_tag_code", Ty::Str(16)),
    opt("female_ring", Ty::Str(32)),
    req("female_melanistic", Ty::Bool),
    req("farmer_agreement", Ty::Enum(FARMER_AGREEMENTS)),
    opt("farmer_contacted_on", Ty::Date),
    opt("remarks", Ty::Str(2000)),
];

pub static VISIT_FIELDS: &[Field] = &[
    req("nest_id", Ty::Id),
    req("visited_at", Ty::Ts),
    opt("eggs_seen", Ty::Int(0, 1_000_000)),
    opt("chicks_seen", Ty::Int(0, 1_000_000)),
    opt("notes", Ty::Str(2000)),
];

pub static CHICK_FIELDS: &[Field] = &[
    req("nest_id", Ty::Id),
    opt("ring_number", Ty::Str(32)),
    opt("weight_g", Ty::Int(1, 1_000_000)),
    req("sex", Ty::Enum(CHICK_SEXES)),
    opt("wing_mm", Ty::Int(1, 1_000_000)),
    opt("ringed_on", Ty::Date),
];

pub static FIELD_DAY_FIELDS: &[Field] = &[
    req("day", Ty::Date),
    req("km", Ty::Int(0, 2000)),
    opt("duration_min", Ty::Int(0, 1440)),
    req("mode", Ty::Enum(FIELD_DAY_MODES)),
    opt("sector_id", Ty::Id),
    req("notes", Ty::Str(500)),
];

pub struct Spec {
    pub table: &'static str,
    pub fields: Vec<&'static Field>,
    pub server_cols: &'static [&'static str],
}

fn build(table: &'static str, own: &'static [Field], server_cols: &'static [&'static str]) -> Spec {
    Spec {
        table,
        fields: META.iter().chain(own.iter()).collect(),
        server_cols,
    }
}

pub fn observation() -> &'static Spec {
    static S: std::sync::OnceLock<Spec> = std::sync::OnceLock::new();
    S.get_or_init(|| {
        build(
            "observations",
            OBSERVATION_FIELDS,
            &["author_id", "region_code", "departement_code", "sector_id"],
        )
    })
}

pub fn nest() -> &'static Spec {
    static S: std::sync::OnceLock<Spec> = std::sync::OnceLock::new();
    S.get_or_init(|| {
        build(
            "nests",
            NEST_FIELDS,
            &[
                "author_id",
                "region_code",
                "departement_code",
                "sector_id",
                "national_code",
            ],
        )
    })
}

pub fn visit() -> &'static Spec {
    static S: std::sync::OnceLock<Spec> = std::sync::OnceLock::new();
    S.get_or_init(|| build("nest_visits", VISIT_FIELDS, &["author_id"]))
}

pub fn field_day() -> &'static Spec {
    static S: std::sync::OnceLock<Spec> = std::sync::OnceLock::new();
    S.get_or_init(|| build("field_days", FIELD_DAY_FIELDS, &["author_id", "staff"]))
}

pub fn chick() -> &'static Spec {
    static S: std::sync::OnceLock<Spec> = std::sync::OnceLock::new();
    S.get_or_init(|| {
        build(
            "nest_chicks",
            CHICK_FIELDS,
            &["author_id", "age_days", "birth_on"],
        )
    })
}
