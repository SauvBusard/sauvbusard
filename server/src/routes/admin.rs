use super::util::*;
use crate::app::AppState;
use crate::auth::extract::{ApiJson, AuthUser};
use crate::domain::actor::{Actor, Role};
use crate::domain::community::public_user;
use crate::domain::time;
use crate::error::{ApiError, ApiResult, FieldError};
use crate::geo::{self, parse_geometry};
use axum::Json;
use axum::extract::{Path, Query, State};
use axum::http::{HeaderValue, StatusCode, header};
use axum::response::{IntoResponse, Response};
use chrono::Datelike;
use serde::Deserialize;
use serde_json::{Value, json};
use sqlx::{Row, SqliteConnection};

fn require_admin(actor: &Actor) -> ApiResult<()> {
    actor.require_admin_session()
}

async fn audit(
    conn: &mut SqliteConnection,
    state: &AppState,
    actor: &Actor,
    action: &str,
    target_type: &str,
    target_id: &str,
    detail: Value,
) -> Result<(), sqlx::Error> {
    crate::auth::accounts::admin_event(
        conn,
        (&actor.id, &actor.pseudonym),
        action,
        (target_type, target_id),
        &detail,
        &state.clock.stamp(),
    )
    .await
}

fn geo_json(body: Value) -> Response {
    let mut res = Json(body).into_response();
    res.headers_mut().insert(
        header::CONTENT_TYPE,
        HeaderValue::from_static("application/geo+json"),
    );
    res
}

async fn season_counts(
    conn: &mut SqliteConnection,
    season: i32,
) -> Result<std::collections::HashMap<String, i64>, sqlx::Error> {
    let rows = sqlx::query(
        "SELECT sector_id, COUNT(*) AS n FROM nests WHERE season_year = ? AND deleted_at IS NULL AND sector_id IS NOT NULL GROUP BY sector_id",
    )
    .bind(season)
    .fetch_all(conn)
    .await?;
    Ok(rows
        .iter()
        .map(|r| (r.get("sector_id"), r.get("n")))
        .collect())
}

async fn feature(
    conn: &mut SqliteConnection,
    id: &str,
    season: i32,
    counts: Option<&std::collections::HashMap<String, i64>>,
    with_source: bool,
) -> Result<Option<Value>, sqlx::Error> {
    let Some(row) = sqlx::query("SELECT id, name, geometry, source FROM sectors WHERE id = ?")
        .bind(id)
        .fetch_optional(&mut *conn)
        .await?
    else {
        return Ok(None);
    };
    let pseudonyms: Vec<String> = sqlx::query_scalar(
        "SELECT u.pseudonym FROM sector_coordinators sc JOIN users u ON u.id = sc.user_id WHERE sc.sector_id = ? ORDER BY u.pseudonym",
    )
    .bind(id)
    .fetch_all(&mut *conn)
    .await?;
    let geometry: Value =
        serde_json::from_str(&row.get::<String, _>("geometry")).unwrap_or(Value::Null);
    let nest_count = match counts {
        Some(c) => c.get(id).copied().unwrap_or(0),
        None => season_counts(&mut *conn, season)
            .await?
            .get(id)
            .copied()
            .unwrap_or(0),
    };
    let source: Option<Value> = row
        .get::<Option<String>, _>("source")
        .and_then(|s| serde_json::from_str(&s).ok());
    let zone_label = source
        .as_ref()
        .and_then(|s| s.get("label").and_then(Value::as_str).map(str::to_string))
        .unwrap_or_else(super::sector_zone::imported_label);
    let mut properties = json!({
        "name": row.get::<String, _>("name"),
        "coordinator_pseudonyms": pseudonyms,
        "season_year": season,
        "season_nest_count": nest_count,
        "zone_label": zone_label,
    });
    if with_source {
        properties["source"] = source.map_or(Value::Null, |mut s| {
            s.as_object_mut().map(|o| o.remove("label"));
            s
        });
    }
    Ok(Some(json!({
        "type": "Feature",
        "id": row.get::<String, _>("id"),
        "geometry": geometry,
        "properties": properties,
    })))
}

pub async fn list_sectors(
    State(state): State<AppState>,
    AuthUser(actor): AuthUser,
) -> ApiResult<Response> {
    let with_source = actor.is_admin();
    let mut conn = state.pool.acquire().await?;
    let ids: Vec<String> = sqlx::query_scalar("SELECT id FROM sectors ORDER BY name, id")
        .fetch_all(&mut *conn)
        .await?;
    let season = time::paris_date(state.clock.now()).year();
    let counts = season_counts(&mut conn, season).await?;
    let mut features = Vec::new();
    for id in ids {
        if let Some(f) = feature(&mut conn, &id, season, Some(&counts), with_source).await? {
            features.push(f);
        }
    }
    Ok(geo_json(
        json!({ "type": "FeatureCollection", "features": features }),
    ))
}

pub struct SectorData {
    pub name: String,
    pub geometry: Value,
    pub bbox: (f64, f64, f64, f64),
    pub source: Option<Value>,
}

fn sector_name(body: &Value) -> Result<String, FieldError> {
    let name = body
        .get("name")
        .and_then(Value::as_str)
        .map(str::trim)
        .unwrap_or_default()
        .to_string();
    if name.is_empty() || name.chars().count() > 128 {
        Err(FieldError::new("name", "1 to 128 characters"))
    } else {
        Ok(name)
    }
}

pub async fn sector_input(state: &AppState, body: &Value) -> ApiResult<SectorData> {
    let Some(source) = body.get("source").filter(|s| !s.is_null()) else {
        return parse_sector(body);
    };
    let name = sector_name(body).map_err(|e| ApiError::validation(vec![e]))?;
    let zone = super::sector_zone::resolve(state, source).await?;
    let bbox = parse_geometry(&zone.geometry)
        .map_err(ApiError::internal)?
        .bbox();
    let mut stored = zone.source;
    stored["label"] = Value::String(zone.label);
    Ok(SectorData {
        name,
        geometry: zone.geometry,
        bbox,
        source: Some(stored),
    })
}

pub fn parse_sector(body: &Value) -> ApiResult<SectorData> {
    let mut errors = Vec::new();
    let name = match sector_name(body) {
        Ok(n) => n,
        Err(e) => {
            errors.push(e);
            String::new()
        }
    };
    let mut geometry = Value::Null;
    let mut bbox = (0.0, 0.0, 0.0, 0.0);
    match body.get("geometry") {
        Some(g) => match parse_geometry(g) {
            Ok(shape) => {
                bbox = shape.bbox();
                geometry = json!({ "type": g["type"], "coordinates": g["coordinates"] });
            }
            Err(e) => errors.push(FieldError::new("geometry", e)),
        },
        None => errors.push(FieldError::new("geometry", "required")),
    }
    if errors.is_empty() {
        Ok(SectorData {
            name,
            geometry,
            bbox,
            source: None,
        })
    } else {
        Err(ApiError::validation(errors))
    }
}

pub async fn insert_sector(
    conn: &mut SqliteConnection,
    id: &str,
    d: &SectorData,
    created_at: &str,
) -> Result<(), sqlx::Error> {
    sqlx::query(
        "INSERT INTO sectors (id, name, geometry, min_lon, min_lat, max_lon, max_lat, source, created_at, updated_at) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
         ON CONFLICT(id) DO UPDATE SET name = excluded.name, geometry = excluded.geometry, min_lon = excluded.min_lon,
         min_lat = excluded.min_lat, max_lon = excluded.max_lon, max_lat = excluded.max_lat, source = excluded.source, updated_at = excluded.updated_at",
    )
    .bind(id)
    .bind(&d.name)
    .bind(d.geometry.to_string())
    .bind(d.bbox.0)
    .bind(d.bbox.1)
    .bind(d.bbox.2)
    .bind(d.bbox.3)
    .bind(d.source.as_ref().map(Value::to_string))
    .bind(created_at)
    .bind(created_at)
    .execute(conn)
    .await?;
    Ok(())
}

fn zone_detail(d: &SectorData) -> Value {
    match d.source.as_ref().and_then(|s| s.get("label")) {
        Some(label) => json!({ "zone": label }),
        None => json!({}),
    }
}

pub async fn create_sector(
    State(state): State<AppState>,
    AuthUser(actor): AuthUser,
    ApiJson(body): ApiJson<Value>,
) -> ApiResult<Response> {
    require_admin(&actor)?;
    let data = sector_input(&state, &body).await?;
    let id = uuid::Uuid::now_v7().to_string();
    let mut tx = state.pool.begin_with("BEGIN IMMEDIATE").await?;
    insert_sector(&mut tx, &id, &data, &time::now()).await?;
    geo::recompute_sectors(&mut tx).await?;
    let season = time::paris_date(state.clock.now()).year();
    let f = feature(&mut tx, &id, season, None, true)
        .await?
        .unwrap_or(Value::Null);
    audit(
        &mut tx,
        &state,
        &actor,
        "sector_created",
        "sector",
        &id,
        zone_detail(&data),
    )
    .await?;
    tx.commit().await?;
    let mut res = geo_json(f);
    *res.status_mut() = StatusCode::CREATED;
    Ok(res)
}

pub async fn put_sector(
    State(state): State<AppState>,
    AuthUser(actor): AuthUser,
    Path(id): Path<String>,
    ApiJson(body): ApiJson<Value>,
) -> ApiResult<Response> {
    require_admin(&actor)?;
    let rename_only = body.get("geometry").is_none_or(Value::is_null)
        && body.get("source").is_none_or(Value::is_null);
    let data = if rename_only {
        None
    } else {
        Some(sector_input(&state, &body).await?)
    };
    let mut tx = state.pool.begin_with("BEGIN IMMEDIATE").await?;
    let season = time::paris_date(state.clock.now()).year();
    if feature(&mut tx, &id, season, None, true).await?.is_none() {
        return Err(ApiError::not_found());
    }
    let detail = match &data {
        Some(d) => {
            insert_sector(&mut tx, &id, d, &time::now()).await?;
            geo::recompute_sectors(&mut tx).await?;
            zone_detail(d)
        }
        None => {
            let name = sector_name(&body).map_err(|e| ApiError::validation(vec![e]))?;
            sqlx::query("UPDATE sectors SET name = ?, updated_at = ? WHERE id = ?")
                .bind(name)
                .bind(time::now())
                .bind(&id)
                .execute(&mut *tx)
                .await?;
            json!({ "renamed": true })
        }
    };
    let season = time::paris_date(state.clock.now()).year();
    let f = feature(&mut tx, &id, season, None, true)
        .await?
        .unwrap_or(Value::Null);
    audit(
        &mut tx,
        &state,
        &actor,
        "sector_updated",
        "sector",
        &id,
        detail,
    )
    .await?;
    tx.commit().await?;
    Ok(geo_json(f))
}

pub async fn delete_sector(
    State(state): State<AppState>,
    AuthUser(actor): AuthUser,
    Path(id): Path<String>,
) -> ApiResult<StatusCode> {
    require_admin(&actor)?;
    let mut tx = state.pool.begin_with("BEGIN IMMEDIATE").await?;
    let n = sqlx::query("DELETE FROM sectors WHERE id = ?")
        .bind(&id)
        .execute(&mut *tx)
        .await?
        .rows_affected();
    if n == 0 {
        return Err(ApiError::not_found());
    }
    geo::recompute_sectors(&mut tx).await?;
    audit(
        &mut tx,
        &state,
        &actor,
        "sector_deleted",
        "sector",
        &id,
        json!({}),
    )
    .await?;
    tx.commit().await?;
    Ok(StatusCode::NO_CONTENT)
}

#[derive(Deserialize)]
pub struct RoleReq {
    role: String,
    sector_ids: Option<Vec<String>>,
}

pub async fn set_role(
    State(state): State<AppState>,
    AuthUser(actor): AuthUser,
    Path(id): Path<String>,
    ApiJson(req): ApiJson<RoleReq>,
) -> ApiResult<Json<Value>> {
    require_admin(&actor)?;
    let Some(grade) = Role::from_code(&req.role) else {
        return Err(ApiError::invalid(
            "role",
            "must be observer, confirmed_observer, data_manager or admin",
        ));
    };
    let mut tx = state.pool.begin_with("BEGIN IMMEDIATE").await?;
    let current: Option<String> = sqlx::query_scalar("SELECT role FROM users WHERE id = ?")
        .bind(&id)
        .fetch_optional(&mut *tx)
        .await?;
    let Some(current) = current else {
        return Err(ApiError::not_found());
    };
    if current == "admin"
        && req.role != "admin"
        && (id == actor.id || crate::auth::accounts::other_active_admins(&mut tx, &id).await? == 0)
    {
        return Err(ApiError::invalid(
            "role",
            "an administrator cannot demote themselves and one active administrator must remain",
        ));
    }
    let sectors = req.sector_ids.unwrap_or_default();
    if !grade.can_hold_sectors() && !sectors.is_empty() {
        return Err(ApiError::invalid(
            "sector_ids",
            "an observer cannot be responsible for a sector",
        ));
    }
    for s in &sectors {
        let n: i64 = sqlx::query_scalar("SELECT COUNT(*) FROM sectors WHERE id = ?")
            .bind(s)
            .fetch_one(&mut *tx)
            .await?;
        if n == 0 {
            return Err(ApiError::invalid("sector_ids", "unknown sector"));
        }
    }
    sqlx::query("UPDATE users SET role = ?, updated_at = ? WHERE id = ?")
        .bind(&req.role)
        .bind(time::now())
        .bind(&id)
        .execute(&mut *tx)
        .await?;
    sqlx::query("DELETE FROM sector_coordinators WHERE user_id = ?")
        .bind(&id)
        .execute(&mut *tx)
        .await?;
    for s in &sectors {
        sqlx::query("INSERT OR IGNORE INTO sector_coordinators (sector_id, user_id) VALUES (?, ?)")
            .bind(s)
            .bind(&id)
            .execute(&mut *tx)
            .await?;
    }
    if req.role != "admin" {
        crate::push::remove_all(&mut tx, &id).await?;
    }
    let at = state.clock.stamp();
    crate::auth::accounts::grade_event(
        &mut tx,
        &id,
        "role_changed",
        &actor.id,
        &at,
        grade.as_str(),
    )
    .await?;
    audit(
        &mut tx,
        &state,
        &actor,
        "role_changed",
        "user",
        &id,
        json!({ "role": grade.as_str(), "previous_role": current, "sector_ids": sectors }),
    )
    .await?;
    let user = public_user(&mut tx, &id, &actor)
        .await?
        .ok_or_else(ApiError::not_found)?;
    tx.commit().await?;
    Ok(Json(user))
}

pub async fn list_audit(
    State(state): State<AppState>,
    AuthUser(actor): AuthUser,
    Query(p): Query<Params>,
) -> ApiResult<Json<Value>> {
    require_admin(&actor)?;
    let lim = limit(&p, 100, 500)?;
    let mut qb = sqlx::QueryBuilder::<sqlx::Sqlite>::new(
        "SELECT rowid AS rid, actor_id, actor_pseudonym, entity_type, entity_id, day, first_at FROM access_audit WHERE 1 = 1",
    );
    if let Some(v) = time_bound(&p, "from", false)? {
        qb.push(" AND first_at >= ").push_bind(v);
    }
    if let Some(v) = time_bound(&p, "to", true)? {
        qb.push(" AND first_at < ").push_bind(v);
    }
    if let Some(v) = p.get("actor_id") {
        qb.push(" AND actor_id = ").push_bind(v.clone());
    }
    match (p.get("entity_type"), p.get("entity_id")) {
        (None, None) => {}
        (None, Some(_)) => {
            return Err(ApiError::invalid("entity_type", "required with entity_id"));
        }
        (Some(t), id) => {
            if t != "export" {
                return Err(ApiError::invalid("entity_type", "unknown entity type"));
            }
            qb.push(" AND entity_type = ").push_bind(t.clone());
            if let Some(id) = id {
                qb.push(" AND entity_id = ").push_bind(id.clone());
            }
        }
    }
    if let Some((at, rid)) = pair_cursor(&p)? {
        let rid: i64 = rid
            .parse()
            .map_err(|_| ApiError::invalid("cursor", "invalid cursor"))?;
        qb.push(" AND (first_at, rowid) < (")
            .push_bind(at)
            .push(", ")
            .push_bind(rid)
            .push(")");
    }
    qb.push(" ORDER BY first_at DESC, rowid DESC LIMIT ")
        .push_bind(lim + 1);
    let rows = qb.build().fetch_all(&state.pool).await?;
    let more = rows.len() as i64 > lim;
    let mut items = Vec::new();
    let mut last = None;
    for r in rows.iter().take(lim as usize) {
        items.push(json!({
            "actor_id": r.get::<String, _>("actor_id"),
            "actor_pseudonym": r.get::<String, _>("actor_pseudonym"),
            "entity_type": r.get::<String, _>("entity_type"),
            "entity_id": r.get::<String, _>("entity_id"),
            "day": r.get::<String, _>("day"),
            "first_at": r.get::<String, _>("first_at"),
        }));
        last = Some((
            r.get::<String, _>("first_at"),
            r.get::<i64, _>("rid").to_string(),
        ));
    }
    Ok(Json(page(items, if more { last } else { None })))
}
