use crate::error::{ApiError, ApiResult};
use crate::geo;
use axum::http::StatusCode;
use serde_json::{Value, json};
use sqlx::{QueryBuilder, Sqlite, SqliteConnection};

pub const KEY: &str = "territory_departements";
pub const DEFAULT: [&str; 3] = ["54", "55", "88"];

pub async fn active(conn: &mut SqliteConnection) -> Result<Vec<String>, sqlx::Error> {
    let raw: Option<String> = sqlx::query_scalar("SELECT value FROM server_state WHERE key = ?")
        .bind(KEY)
        .fetch_optional(conn)
        .await?;
    let stored: Vec<String> = raw
        .and_then(|r| serde_json::from_str(&r).ok())
        .unwrap_or_default();
    Ok(if stored.is_empty() {
        DEFAULT.iter().map(|c| c.to_string()).collect()
    } else {
        stored
    })
}

pub fn names(codes: &[String]) -> Vec<String> {
    let mut sorted: Vec<&String> = codes.iter().collect();
    sorted.sort();
    sorted
        .into_iter()
        .map(|c| {
            geo::departements()
                .iter()
                .find(|d| &d.code == c)
                .map_or_else(|| c.clone(), |d| d.name.clone())
        })
        .collect()
}

pub fn label(codes: &[String]) -> String {
    names(codes).join(", ")
}

pub fn message(codes: &[String]) -> String {
    format!("Hors du territoire suivi : {}", label(codes))
}

pub fn payload(codes: &[String]) -> Value {
    let mut sorted = codes.to_vec();
    sorted.sort();
    json!({ "departements": sorted, "label_fr": label(codes) })
}

pub fn is_known(code: &str) -> bool {
    geo::departements().iter().any(|d| d.code == code)
}

pub fn departement_of_insee(insee: &str) -> Option<String> {
    let n = if insee.starts_with("97") { 3 } else { 2 };
    insee.get(..n).map(str::to_string)
}

pub fn contains(codes: &[String], departement: Option<&str>) -> bool {
    departement.is_some_and(|d| codes.iter().any(|c| c == d))
}

pub async fn guard(
    conn: &mut SqliteConnection,
    departement: Option<&str>,
    previous: Option<Option<&str>>,
) -> ApiResult<()> {
    if previous.is_some_and(|p| p == departement) {
        return Ok(());
    }
    let codes = active(conn).await?;
    if contains(&codes, departement) {
        return Ok(());
    }
    Err(
        ApiError::code(StatusCode::UNPROCESSABLE_ENTITY, "outside_territory")
            .detail(message(&codes)),
    )
}

pub fn push_scope(qb: &mut QueryBuilder<Sqlite>, column: &str, codes: &[String], inside: bool) {
    if inside {
        qb.push(format!(" AND {column} IN ("));
        let mut sep = qb.separated(", ");
        for c in codes {
            sep.push_bind(c.clone());
        }
        qb.push(")");
    } else {
        qb.push(format!(" AND ({column} IS NULL OR {column} NOT IN ("));
        let mut sep = qb.separated(", ");
        for c in codes {
            sep.push_bind(c.clone());
        }
        qb.push("))");
    }
}

#[derive(Clone, Copy, PartialEq, Eq)]
pub enum Scope {
    In,
    Out,
    All,
}

impl Scope {
    pub fn parse(v: Option<&str>) -> Option<Scope> {
        match v {
            None | Some("in") => Some(Scope::In),
            Some("out") => Some(Scope::Out),
            Some("all") => Some(Scope::All),
            _ => None,
        }
    }
}

pub async fn outside_counts(
    conn: &mut SqliteConnection,
    codes: &[String],
) -> Result<(i64, i64), sqlx::Error> {
    let mut counts = [0i64; 2];
    for (i, table) in ["nests", "observations"].iter().enumerate() {
        let mut qb = QueryBuilder::<Sqlite>::new(format!(
            "SELECT COUNT(*) FROM {table} WHERE deleted_at IS NULL"
        ));
        push_scope(&mut qb, "departement_code", codes, false);
        counts[i] = qb.build_query_scalar().fetch_one(&mut *conn).await?;
    }
    Ok((counts[0], counts[1]))
}
