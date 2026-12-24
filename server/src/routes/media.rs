use super::util::*;
use crate::app::AppState;
use crate::auth::extract::AuthUser;
use crate::domain::actor::Role;
use crate::domain::store::{photo_json, video_json};
use crate::error::{ApiError, ApiResult};
use crate::moderation::guard::media_visible;
use crate::moderation::{Target, under_review};
use crate::trash;
use axum::Json;
use axum::extract::{Query, State};
use serde_json::{Value, json};
use sqlx::sqlite::SqliteRow;
use sqlx::{QueryBuilder, Row, Sqlite};

struct Filter {
    kind: Option<String>,
    mine: bool,
    author_id: Option<String>,
    species: Vec<String>,
    from: Option<String>,
    to: Option<String>,
    sector_id: Option<String>,
    departement: Option<String>,
}

const PARENT_DATE: &str = "COALESCE(o.observed_at, COALESCE(n.nest_found_on, n.season_year || '-01-01') || 'T00:00:00.000Z')";

fn push_filters(qb: &mut QueryBuilder<Sqlite>, f: &Filter, viewer_id: &str) {
    if let Some(k) = &f.kind {
        qb.push(" AND m.kind = ").push_bind(k.clone());
    }
    if f.mine {
        qb.push(" AND m.author_id = ")
            .push_bind(viewer_id.to_string());
    }
    if let Some(a) = &f.author_id {
        qb.push(" AND m.author_id = ").push_bind(a.clone());
    }
    if !f.species.is_empty() {
        qb.push(" AND COALESCE(o.species, n.species) IN (");
        let mut sep = qb.separated(", ");
        for s in &f.species {
            sep.push_bind(s.clone());
        }
        qb.push(")");
    }
    if let Some(v) = &f.from {
        qb.push(format!(" AND {PARENT_DATE} >= "))
            .push_bind(v.clone());
    }
    if let Some(v) = &f.to {
        qb.push(format!(" AND {PARENT_DATE} < "))
            .push_bind(v.clone());
    }
    if let Some(v) = &f.sector_id {
        qb.push(" AND COALESCE(o.sector_id, n.sector_id) = ")
            .push_bind(v.clone());
    }
    if let Some(v) = &f.departement {
        qb.push(" AND COALESCE(o.departement_code, n.departement_code) = ")
            .push_bind(v.clone());
    }
}

async fn item(
    conn: &mut sqlx::SqliteConnection,
    state: &AppState,
    viewer: &crate::domain::actor::Actor,
    r: &SqliteRow,
) -> ApiResult<Value> {
    let kind: String = r.get("kind");
    let id: String = r.get("id");
    let (photo, video) = if kind == "photo" {
        let row = sqlx::query("SELECT * FROM photos WHERE id = ?")
            .bind(&id)
            .fetch_one(&mut *conn)
            .await?;
        let mut v = photo_json(&row);
        v["under_review"] = under_review(&mut *conn, Target::Photo, &id).await?.into();
        (v, Value::Null)
    } else {
        let row = sqlx::query("SELECT * FROM videos WHERE id = ?")
            .bind(&id)
            .fetch_one(&mut *conn)
            .await?;
        let mut v = video_json(&row, viewer, &state.signer);
        v["under_review"] = under_review(&mut *conn, Target::Video, &id).await?.into();
        (Value::Null, v)
    };
    let observation: Option<String> = r.get("observation_id");
    let (parent_type, parent_id, species, date) = match observation {
        Some(o) => (
            "observation",
            o,
            r.get::<Option<String>, _>("o_species"),
            r.get::<Option<String>, _>("o_observed_at")
                .unwrap_or_default(),
        ),
        None => (
            "nest",
            r.get::<Option<String>, _>("nest_id").unwrap_or_default(),
            r.get::<Option<String>, _>("n_species"),
            r.get::<Option<String>, _>("n_found_on").unwrap_or_else(|| {
                format!("{}-01-01", r.get::<Option<i64>, _>("n_year").unwrap_or(0))
            }),
        ),
    };
    let date: String = date.chars().take(10).collect();
    let pseudonym: Option<String> = sqlx::query_scalar(
        "SELECT CASE WHEN deletion_due_at IS NULL THEN pseudonym END FROM users WHERE id = ?",
    )
    .bind(r.get::<Option<String>, _>("author_id"))
    .fetch_optional(&mut *conn)
    .await?
    .flatten();
    Ok(json!({
        "kind": kind,
        "photo": photo,
        "video": video,
        "parent_type": parent_type,
        "parent_id": parent_id,
        "parent_label": trash::label(parent_type, species.as_deref(), &date),
        "species": species.clone().unwrap_or_else(|| "unknown".into()),
        "date": date,
        "author_pseudonym": pseudonym,
        "author_hidden": false,
    }))
}

pub async fn list(
    State(state): State<AppState>,
    AuthUser(actor): AuthUser,
    Query(p): Query<Params>,
) -> ApiResult<Json<Value>> {
    actor.require_grade(Role::ConfirmedObserver)?;
    let kind = match p.get("type").map(String::as_str) {
        None => None,
        Some(k @ ("photo" | "video")) => Some(k.to_string()),
        Some(_) => return Err(ApiError::invalid("type", "must be photo or video")),
    };
    let filter = Filter {
        kind,
        mine: flag(&p, "mine")?,
        author_id: uuid_param(&p, "author_id")?,
        species: species(&p)?,
        from: time_bound(&p, "from", false)?,
        to: time_bound(&p, "to", true)?,
        sector_id: uuid_param(&p, "sector_id")?,
        departement: text(&p, "departement", 1, 4)?,
    };
    let limit = limit(&p, 100, 500)?;
    let mut cursor = pair_cursor(&p)?;
    let mut items: Vec<Value> = Vec::new();
    let mut conn = state.pool.acquire().await?;
    let mut last_taken: Option<(String, String)> = None;
    let mut more = false;
    'pages: loop {
        let mut qb = QueryBuilder::<Sqlite>::new(
            "SELECT m.kind, m.id, m.created_at, m.author_id, m.observation_id, m.nest_id, o.species AS o_species, o.observed_at AS o_observed_at, n.species AS n_species, n.nest_found_on AS n_found_on, n.season_year AS n_year FROM (SELECT 'photo' AS kind, id, created_at, author_id, observation_id, nest_id FROM photos WHERE deleted_at IS NULL UNION ALL SELECT 'video', id, created_at, author_id, observation_id, nest_id FROM videos WHERE deleted_at IS NULL AND (status = 'ready' OR author_id = ",
        );
        qb.push_bind(actor.id.clone());
        qb.push(")) m LEFT JOIN observations o ON o.id = m.observation_id LEFT JOIN nests n ON n.id = m.nest_id WHERE (m.observation_id IS NULL OR o.deleted_at IS NULL) AND (m.nest_id IS NULL OR n.deleted_at IS NULL)");
        push_filters(&mut qb, &filter, &actor.id);
        if let Some((at, id)) = &cursor {
            qb.push(" AND (m.created_at, m.id) < (")
                .push_bind(at.clone())
                .push(", ")
                .push_bind(id.clone())
                .push(")");
        }
        let chunk = (limit + 1) * 2;
        qb.push(" ORDER BY m.created_at DESC, m.id DESC LIMIT ")
            .push_bind(chunk);
        let rows = qb.build().fetch_all(&mut *conn).await?;
        let exhausted = (rows.len() as i64) < chunk;
        for r in &rows {
            let id: String = r.get("id");
            let target = if r.get::<String, _>("kind") == "photo" {
                Target::Photo
            } else {
                Target::Video
            };
            cursor = Some((r.get::<String, _>("created_at"), id.clone()));
            if !media_visible(&mut conn, &actor, target, &id).await? {
                continue;
            }
            if items.len() as i64 == limit {
                more = true;
                break 'pages;
            }
            last_taken = Some((r.get::<String, _>("created_at"), id));
            items.push(item(&mut conn, &state, &actor, r).await?);
        }
        if exhausted {
            break;
        }
    }
    let next = if more { last_taken } else { None };
    Ok(Json(page(items, next)))
}
