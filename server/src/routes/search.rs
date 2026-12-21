use super::util::*;
use crate::app::AppState;
use crate::auth::extract::AuthUser;
use crate::domain::actor::Actor;
use crate::domain::listing::{contains, prefix, push_nest_exact};
use crate::domain::reference::SPECIES;
use crate::error::{ApiError, ApiResult};
use crate::moderation::HIDDEN_PSEUDONYM;
use axum::Json;
use axum::extract::{Query, State};
use serde_json::{Value, json};
use sqlx::{QueryBuilder, Row, Sqlite, SqliteConnection};
use std::time::Duration;

fn species_label(code: &str) -> &'static str {
    SPECIES
        .iter()
        .find(|(c, _)| *c == code)
        .map_or("Busard", |(_, l)| *l)
}

fn french_date(date: &str) -> String {
    match (date.get(0..4), date.get(5..7), date.get(8..10)) {
        (Some(y), Some(m), Some(d)) => format!("{d}/{m}/{y}"),
        _ => date.to_string(),
    }
}

fn sublabel(date: Option<String>, departement: Option<String>) -> Value {
    match (date, departement) {
        (Some(d), Some(dep)) => json!(format!("{d} · {dep}")),
        (Some(d), None) => json!(d),
        (None, Some(dep)) => json!(dep),
        (None, None) => Value::Null,
    }
}

fn hex_prefix(q: &str) -> Option<String> {
    let id = q.to_ascii_lowercase();
    let hex = id.chars().filter(char::is_ascii_hexdigit).count();
    (hex >= 8 && id.chars().all(|c| c.is_ascii_hexdigit() || c == '-')).then_some(id)
}

fn starts(value: &Option<String>, q: &str) -> bool {
    value
        .as_deref()
        .is_some_and(|v| v.to_lowercase().starts_with(&q.to_lowercase()))
}

async fn observations(
    conn: &mut SqliteConnection,
    viewer: &Actor,
    q: &str,
    limit: i64,
) -> ApiResult<Vec<Value>> {
    let mut qb = QueryBuilder::<Sqlite>::new(
        "SELECT o.id, o.species, o.observed_at, o.departement_code, o.breeding_index, o.author_id, o.sector_id, o.wing_tag_code, o.ring_number FROM observations o WHERE o.deleted_at IS NULL AND (o.wing_tag_code LIKE ",
    );
    let p = prefix(q);
    qb.push_bind(p.clone())
        .push(" ESCAPE '\\' OR o.ring_number LIKE ")
        .push_bind(p)
        .push(" ESCAPE '\\'");
    if let Some(id) = hex_prefix(q) {
        qb.push(" OR o.id LIKE ")
            .push_bind(prefix(&id))
            .push(" ESCAPE '\\'");
    }
    qb.push(") ORDER BY o.observed_at DESC, o.id DESC LIMIT ")
        .push_bind(limit);
    let rows = qb.build().fetch_all(&mut *conn).await?;
    Ok(rows
        .iter()
        .map(|r| {
            let id: String = r.get("id");
            let wing: Option<String> = r.get("wing_tag_code");
            let ring: Option<String> = r.get("ring_number");
            let code = if starts(&wing, q) {
                wing
            } else if starts(&ring, q) {
                ring
            } else {
                None
            }
            .unwrap_or_else(|| id.chars().take(8).collect());
            let author: Option<String> = r.get("author_id");
            let sector: Option<String> = r.get("sector_id");
            let exact = r.get::<i64, _>("breeding_index") < 3
                || viewer.is_author(author.as_deref())
                || viewer.privileged_on(sector.as_deref());
            json!({
                "kind": "observation",
                "id": id,
                "label": format!("{} · {code}", species_label(&r.get::<String, _>("species"))),
                "sublabel": sublabel(
                    Some(french_date(&r.get::<String, _>("observed_at"))),
                    r.get("departement_code"),
                ),
                "location_precision": if exact { "exact" } else { "blurred" },
            })
        })
        .collect())
}

async fn nests(
    conn: &mut SqliteConnection,
    viewer: &Actor,
    q: &str,
    limit: i64,
) -> ApiResult<Vec<Value>> {
    let mut qb = QueryBuilder::<Sqlite>::new(
        "SELECT n.id, n.species, n.season_year, n.nest_found_on, n.departement_code, n.author_id, n.sector_id, n.national_code, n.local_code, n.lieu_dit, n.male_tag_code, n.male_ring, n.female_tag_code, n.female_ring FROM nests n WHERE n.deleted_at IS NULL AND (",
    );
    let p = prefix(q);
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
    if let Some(id) = hex_prefix(q) {
        qb.push(" OR n.id LIKE ")
            .push_bind(prefix(&id))
            .push(" ESCAPE '\\'");
    }
    qb.push(" OR (");
    push_nest_exact(&mut qb, viewer);
    qb.push(" AND (");
    let c = contains(q);
    for (i, col) in ["national_code", "local_code", "lieu_dit", "commune_insee"]
        .iter()
        .enumerate()
    {
        if i > 0 {
            qb.push(" OR ");
        }
        qb.push(format!("n.{col} LIKE "))
            .push_bind(c.clone())
            .push(" ESCAPE '\\'");
    }
    qb.push("))) ORDER BY n.updated_at DESC, n.id DESC LIMIT ")
        .push_bind(limit);
    let rows = qb.build().fetch_all(&mut *conn).await?;
    Ok(rows
        .iter()
        .map(|r| {
            let author: Option<String> = r.get("author_id");
            let sector: Option<String> = r.get("sector_id");
            let exact =
                viewer.is_author(author.as_deref()) || viewer.privileged_on(sector.as_deref());
            let species = species_label(&r.get::<String, _>("species"));
            let tags: Vec<Option<String>> = [
                "male_tag_code",
                "male_ring",
                "female_tag_code",
                "female_ring",
            ]
            .iter()
            .map(|c| r.get::<Option<String>, _>(*c))
            .collect();
            let tag = tags.iter().find(|t| starts(t, q)).cloned().flatten();
            let label = if exact {
                r.get::<Option<String>, _>("national_code")
                    .or_else(|| r.get("local_code"))
                    .or_else(|| r.get("lieu_dit"))
                    .map(|c| format!("{species} · {c}"))
                    .unwrap_or_else(|| species.to_string())
            } else {
                tag.map_or_else(
                    || format!("Nid · {species}"),
                    |t| format!("{species} · {t}"),
                )
            };
            let date = r
                .get::<Option<String>, _>("nest_found_on")
                .map(|d| french_date(&d))
                .unwrap_or_else(|| r.get::<i64, _>("season_year").to_string());
            json!({
                "kind": "nest",
                "id": r.get::<String, _>("id"),
                "label": label,
                "sublabel": sublabel(Some(date), r.get("departement_code")),
                "location_precision": if exact { "exact" } else { "blurred" },
            })
        })
        .collect())
}

async fn users(
    conn: &mut SqliteConnection,
    viewer: &Actor,
    q: &str,
    limit: i64,
) -> ApiResult<Vec<Value>> {
    let p = prefix(q);
    let rows = sqlx::query(
        "SELECT id, pseudonym, display_name,
                EXISTS (SELECT 1 FROM user_blocks b WHERE b.blocker_id = ?1 AND b.blocked_id = users.id) AS hidden
         FROM users
         WHERE status = 'active' AND deletion_due_at IS NULL
           AND (pseudonym LIKE ?2 ESCAPE '\\' OR display_name LIKE ?2 ESCAPE '\\')
         ORDER BY pseudonym LIMIT ?3",
    )
    .bind(&viewer.id)
    .bind(p)
    .bind(limit)
    .fetch_all(&mut *conn)
    .await?;
    Ok(rows
        .iter()
        .map(|r| {
            let hidden = r.get::<i64, _>("hidden") == 1;
            json!({
                "kind": "user",
                "id": r.get::<String, _>("id"),
                "label": if hidden { HIDDEN_PSEUDONYM.to_string() } else { r.get::<String, _>("pseudonym") },
                "sublabel": if hidden { Value::Null } else { r.get::<Option<String>, _>("display_name").map_or(Value::Null, Value::from) },
            })
        })
        .collect())
}

async fn sectors(conn: &mut SqliteConnection, q: &str, limit: i64) -> ApiResult<Vec<Value>> {
    let rows = sqlx::query(
        "SELECT id, name FROM sectors WHERE name LIKE ? ESCAPE '\\' ORDER BY name LIMIT ?",
    )
    .bind(contains(q))
    .bind(limit)
    .fetch_all(&mut *conn)
    .await?;
    Ok(rows
        .iter()
        .map(|r| {
            json!({
                "kind": "sector",
                "id": r.get::<String, _>("id"),
                "label": r.get::<String, _>("name"),
                "sublabel": Value::Null,
            })
        })
        .collect())
}

fn rank(hit: &Value, q: &str) -> u8 {
    let label = hit["label"].as_str().unwrap_or_default().to_lowercase();
    let q = q.to_lowercase();
    let mut parts = label.split(" · ");
    if label == q || parts.any(|p| p == q) {
        0
    } else if label.starts_with(&q) || label.split(" · ").any(|p| p.starts_with(&q)) {
        1
    } else {
        2
    }
}

pub async fn search(
    State(state): State<AppState>,
    AuthUser(actor): AuthUser,
    Query(p): Query<Params>,
) -> ApiResult<Json<Value>> {
    state
        .limiter
        .check(&format!("search:{}", actor.id), 60, Duration::from_secs(60))
        .map_err(ApiError::rate_limited)?;
    let q = text(&p, "q", 2, 64)?.ok_or_else(|| ApiError::invalid("q", "required"))?;
    let limit = match int(&p, "limit")? {
        None => 10,
        Some(n) if (1..=20).contains(&n) => n,
        Some(_) => return Err(ApiError::invalid("limit", "must be between 1 and 20")),
    };
    let mut conn = state.pool.acquire().await?;
    let mut hits = Vec::new();
    hits.extend(nests(&mut conn, &actor, &q, limit).await?);
    hits.extend(observations(&mut conn, &actor, &q, limit).await?);
    hits.extend(users(&mut conn, &actor, &q, limit).await?);
    hits.extend(sectors(&mut conn, &q, limit).await?);
    hits.sort_by_key(|h| rank(h, &q));
    hits.truncate(limit as usize);
    Ok(Json(json!({ "items": hits })))
}
