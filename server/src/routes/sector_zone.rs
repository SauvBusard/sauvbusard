use crate::app::AppState;
use crate::auth::extract::{ApiJson, AuthUser};
use crate::error::{ApiError, ApiResult, FieldError};
use crate::geo::communes::{self, CommuneError, MAX_COMMUNES};
use crate::geo::shape::{self, Poly, Pt};
use crate::geo::{self, parse_geometry};
use axum::Json;
use axum::extract::{Query, State};
use axum::http::StatusCode;
use serde::Deserialize;
use serde_json::{Value, json};
use sqlx::Row;

const MAX_SHAPES: usize = 50;
const MAX_POINTS: usize = 5000;
const MIN_OVERLAP_KM2: f64 = 0.0005;

pub struct Zone {
    pub geometry: Value,
    pub source: Value,
    pub label: String,
    pub polys: Vec<Poly>,
}

fn invalid(message: &str) -> ApiError {
    ApiError::validation(vec![FieldError::new("source", message)])
}

fn geo_unavailable() -> ApiError {
    ApiError::code(StatusCode::SERVICE_UNAVAILABLE, "geo_unavailable").detail(
        "Le service des contours officiels (geo.api.gouv.fr) ne répond pas. Réessayez dans un instant, ou dessinez la zone sur la carte.",
    )
}

fn commune_error(e: CommuneError) -> ApiError {
    match e {
        CommuneError::Unavailable => geo_unavailable(),
        CommuneError::Unknown(code) => invalid(&format!("unknown commune {code}")),
    }
}

fn codes_of(v: &Value, field: &str) -> ApiResult<Vec<String>> {
    let mut out: Vec<String> = Vec::new();
    for item in v.get(field).and_then(Value::as_array).into_iter().flatten() {
        let code = item
            .as_str()
            .or_else(|| item.get("code").and_then(Value::as_str))
            .ok_or_else(|| invalid(&format!("{field}: code required")))?
            .to_string();
        if !out.contains(&code) {
            out.push(code);
        }
    }
    Ok(out)
}

fn drawn_of(v: &Value) -> ApiResult<(Vec<Value>, Vec<Poly>)> {
    let shapes = v
        .get("drawn")
        .and_then(Value::as_array)
        .cloned()
        .unwrap_or_default();
    if shapes.len() > MAX_SHAPES {
        return Err(invalid("too many drawn shapes"));
    }
    let mut polys = Vec::new();
    for s in &shapes {
        let pts = s
            .as_array()
            .ok_or_else(|| invalid("a shape is a list of points"))?;
        if pts.len() < 3 || pts.len() > MAX_POINTS {
            return Err(invalid("a shape needs 3 to 5000 points"));
        }
        let mut ring: Vec<Pt> = Vec::new();
        for p in pts {
            let (Some(x), Some(y)) = (
                p.get(0).and_then(Value::as_f64),
                p.get(1).and_then(Value::as_f64),
            ) else {
                return Err(invalid("invalid point"));
            };
            if !(-180.0..=180.0).contains(&x) || !(-90.0..=90.0).contains(&y) {
                return Err(invalid("point out of range"));
            }
            ring.push([geo::round5(x), geo::round5(y)]);
        }
        polys.push(vec![ring]);
    }
    Ok((shapes, polys))
}

fn label(
    drawn: usize,
    deps: &[(String, String)],
    coms: &[(String, String)],
    imported: bool,
) -> String {
    let mut parts = Vec::new();
    if drawn > 0 {
        parts.push(if drawn == 1 {
            "Zone dessinée".to_string()
        } else {
            format!("{drawn} zones dessinées")
        });
    }
    let names = |list: &[(String, String)]| {
        list.iter()
            .map(|(_, n)| n.as_str())
            .collect::<Vec<_>>()
            .join(", ")
    };
    match deps.len() {
        0 => {}
        1..=3 => parts.push(format!(
            "{} : {}",
            if deps.len() == 1 {
                "Département"
            } else {
                "Départements"
            },
            names(deps)
        )),
        n => parts.push(format!("{n} départements")),
    }
    match coms.len() {
        0 => {}
        1..=3 => parts.push(format!(
            "{} : {}",
            if coms.len() == 1 {
                "Commune"
            } else {
                "Communes"
            },
            names(coms)
        )),
        n => parts.push(format!("{n} communes")),
    }
    if imported {
        parts.push("Zone importée (GeoJSON)".to_string());
    }
    parts.join(" + ")
}

pub fn imported_label() -> String {
    label(0, &[], &[], true)
}

async fn territory_codes(state: &AppState) -> ApiResult<Vec<String>> {
    let mut conn = state.pool.acquire().await?;
    Ok(crate::domain::territory::active(&mut conn).await?)
}

fn outside(codes: &[String]) -> ApiError {
    ApiError::code(StatusCode::UNPROCESSABLE_ENTITY, "outside_territory")
        .detail(crate::domain::territory::message(codes))
}

pub async fn resolve(state: &AppState, source: &Value) -> ApiResult<Zone> {
    if !source.is_object() {
        return Err(invalid("source must be an object"));
    }
    let territory = territory_codes(state).await?;
    let (drawn_raw, drawn_polys) = drawn_of(source)?;
    let drawn_count = drawn_polys.len();
    let mut parts = vec![drawn_polys];
    let mut dep_list: Vec<(String, String)> = Vec::new();
    for code in codes_of(source, "departements")? {
        let d = geo::departements()
            .iter()
            .find(|d| d.code == code)
            .ok_or_else(|| invalid(&format!("unknown departement {code}")))?;
        if !crate::domain::territory::contains(&territory, Some(&d.code)) {
            return Err(outside(&territory));
        }
        parts.push(shape::polygons_of(&d.geometry));
        dep_list.push((d.code.clone(), d.name.clone()));
    }
    let com_codes = codes_of(source, "communes")?;
    if com_codes.len() > MAX_COMMUNES {
        return Err(invalid("too many communes"));
    }
    let mut com_list: Vec<(String, String)> = Vec::new();
    for code in &com_codes {
        let dep = crate::domain::territory::departement_of_insee(code);
        if !crate::domain::territory::contains(&territory, dep.as_deref()) {
            return Err(outside(&territory));
        }
    }
    if !com_codes.is_empty() {
        let found = communes::boundaries(&state.pool, &state.config.geo_api_url, &com_codes)
            .await
            .map_err(commune_error)?;
        for b in found {
            parts.push(shape::polygons_of(&b.geometry));
            com_list.push((b.code, b.name));
        }
    }
    let imported = match source.get("imported").filter(|v| !v.is_null()) {
        Some(g) => {
            parse_geometry(g).map_err(|e| invalid(&format!("imported: {e}")))?;
            parts.push(shape::polygons_of(g));
            Some(json!({ "type": g["type"], "coordinates": g["coordinates"] }))
        }
        None => None,
    };
    if parts.iter().all(Vec::is_empty) {
        return Err(invalid("the zone is empty"));
    }
    let polys = shape::union(&parts);
    if shape::area_km2(&polys) <= 0.0 {
        return Err(invalid("the zone has no area"));
    }
    let geometry = shape::geometry_of(&polys);
    let label = label(drawn_count, &dep_list, &com_list, imported.is_some());
    let source = json!({
        "drawn": drawn_raw,
        "departements": dep_list.iter().map(|(c, n)| json!({ "code": c, "name": n })).collect::<Vec<_>>(),
        "communes": com_list.iter().map(|(c, n)| json!({ "code": c, "name": n })).collect::<Vec<_>>(),
        "imported": imported,
    });
    Ok(Zone {
        geometry,
        source,
        label,
        polys,
    })
}

#[derive(Deserialize)]
pub struct PreviewReq {
    source: Value,
    sector_id: Option<String>,
}

pub async fn preview(
    State(state): State<AppState>,
    AuthUser(actor): AuthUser,
    ApiJson(req): ApiJson<PreviewReq>,
) -> ApiResult<Json<Value>> {
    actor.require_admin_session()?;
    let zone = resolve(&state, &req.source).await?;
    let shape = parse_geometry(&zone.geometry).map_err(ApiError::internal)?;
    let mut conn = state.pool.acquire().await?;
    let own: Option<(String, String)> = match &req.sector_id {
        Some(id) => {
            sqlx::query_as("SELECT created_at, id FROM sectors WHERE id = ?")
                .bind(id)
                .fetch_optional(&mut *conn)
                .await?
        }
        None => None,
    };
    let rows =
        sqlx::query("SELECT id, name, geometry, created_at FROM sectors ORDER BY created_at, id")
            .fetch_all(&mut *conn)
            .await?;
    let (min_lon, min_lat, max_lon, max_lat) = shape.bbox();
    let mut points: Vec<(bool, f64, f64)> = Vec::new();
    for (is_nest, table) in [(true, "nests"), (false, "observations")] {
        let rows: Vec<(f64, f64)> = sqlx::query_as(sqlx::AssertSqlSafe(format!(
            "SELECT lat, lon FROM {table} WHERE deleted_at IS NULL AND lon BETWEEN ?1 AND ?2 AND lat BETWEEN ?3 AND ?4"
        )))
        .bind(min_lon)
        .bind(max_lon)
        .bind(min_lat)
        .bind(max_lat)
        .fetch_all(&mut *conn)
        .await?;
        points.extend(
            rows.into_iter()
                .filter(|(lat, lon)| shape.contains(*lon, *lat))
                .map(|(lat, lon)| (is_nest, lat, lon)),
        );
    }
    let mut overlaps = Vec::new();
    let mut older: Vec<geo::MultiPolygon> = Vec::new();
    for r in &rows {
        let id: String = r.get("id");
        if req.sector_id.as_deref() == Some(id.as_str()) {
            continue;
        }
        let Ok(g) = serde_json::from_str::<Value>(&r.get::<String, _>("geometry")) else {
            continue;
        };
        let (Ok(other), other_polys) = (parse_geometry(&g), shape::polygons_of(&g)) else {
            continue;
        };
        let common = shape::area_km2(&shape::intersection(&zone.polys, &other_polys));
        let created: String = r.get("created_at");
        let wins = own.as_ref().is_none_or(|(t, own_id)| {
            (created.as_str(), id.as_str()) < (t.as_str(), own_id.as_str())
        });
        if common >= MIN_OVERLAP_KM2 {
            let inside = points
                .iter()
                .filter(|(_, lat, lon)| other.contains(*lon, *lat))
                .collect::<Vec<_>>();
            overlaps.push(json!({
                "id": id,
                "name": r.get::<String, _>("name"),
                "area_km2": (common * 1000.0).round() / 1000.0,
                "other_wins": wins,
                "nest_count": inside.iter().filter(|p| p.0).count(),
                "observation_count": inside.iter().filter(|p| !p.0).count(),
            }));
        }
        if wins {
            older.push(other);
        }
    }
    let mine: Vec<&(bool, f64, f64)> = points
        .iter()
        .filter(|(_, lat, lon)| !older.iter().any(|o| o.contains(*lon, *lat)))
        .collect();
    let area = shape::area_km2(&zone.polys);
    Ok(Json(json!({
        "geometry": zone.geometry,
        "source": zone.source,
        "zone_label": zone.label,
        "area_km2": (area * 100.0).round() / 100.0,
        "nest_count": mine.iter().filter(|p| p.0).count(),
        "observation_count": mine.iter().filter(|p| !p.0).count(),
        "overlaps": overlaps,
    })))
}

pub async fn departements(
    State(state): State<AppState>,
    AuthUser(actor): AuthUser,
) -> ApiResult<Json<Value>> {
    actor.require_admin_session()?;
    let territory = territory_codes(&state).await?;
    let mut items: Vec<Value> = geo::departements()
        .iter()
        .filter(|d| territory.contains(&d.code))
        .map(|d| json!({ "code": d.code, "name": d.name, "region_name": d.region_name }))
        .collect();
    items.sort_by(|a, b| a["code"].as_str().cmp(&b["code"].as_str()));
    Ok(Json(json!({ "items": items })))
}

#[derive(Deserialize)]
pub struct CommuneQuery {
    q: Option<String>,
}

pub async fn commune_search(
    State(state): State<AppState>,
    AuthUser(actor): AuthUser,
    Query(q): Query<CommuneQuery>,
) -> ApiResult<Json<Value>> {
    actor.require_admin_session()?;
    let items = communes::search(&state.config.geo_api_url, q.q.as_deref().unwrap_or(""))
        .await
        .map_err(commune_error)?;
    let territory = territory_codes(&state).await?;
    let items: Vec<Value> = items
        .into_iter()
        .filter(|c| {
            c["departement_code"]
                .as_str()
                .is_some_and(|d| territory.iter().any(|t| t == d))
        })
        .collect();
    Ok(Json(json!({ "items": items })))
}
