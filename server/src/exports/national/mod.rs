pub mod effort;
pub mod fill;
pub mod fixture;
pub mod xlsx;

use crate::app::AppState;
use crate::auth::extract::{ApiJson, AuthUser};
use crate::domain::actor::{Actor, Role};
use crate::domain::{spec, store, time};
use crate::error::{ApiError, ApiResult, FieldError};
use crate::routes::util::{Params, int};
use axum::Json;
use axum::extract::{Path, Query, RawQuery, State};
use axum::http::{HeaderValue, StatusCode, header};
use axum::response::{IntoResponse, Response};
use effort::DayData;
use fill::{Geo, NestData, SHEETS_PER_BOOK};
use serde_json::Value;
use sqlx::{Row, SqlitePool};
use std::io::{Cursor, Write};
use xlsx::Package;

pub const XLSX_TYPE: &str = "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet";
pub const TEMPLATE: &[u8] = include_bytes!("../../../assets/national-template.xlsx");

pub fn volunteer_id(v: &Value) -> Result<Option<String>, FieldError> {
    match v {
        Value::Null => Ok(None),
        Value::String(s) if s.trim().is_empty() => Ok(None),
        Value::String(s)
            if (1..=10).contains(&s.trim().len())
                && s.trim().bytes().all(|b| b.is_ascii_digit()) =>
        {
            Ok(Some(s.trim().to_string()))
        }
        _ => Err(FieldError::new(
            "national_volunteer_id",
            "1 to 10 digits, or null",
        )),
    }
}

pub fn can_export_national_xlsx(actor: &Actor) -> ApiResult<()> {
    match actor.role {
        Role::DataManager => Ok(()),
        Role::Admin => actor.require_admin_session(),
        Role::Observer | Role::ConfirmedObserver => {
            Err(ApiError::forbidden("national_export_forbidden"))
        }
    }
}

async fn admin_set_volunteer(
    State(state): State<AppState>,
    AuthUser(actor): AuthUser,
    Path(id): Path<String>,
    ApiJson(body): ApiJson<Value>,
) -> ApiResult<Json<Value>> {
    actor.require_admin_session()?;
    let Some(v) = body.get("national_volunteer_id") else {
        return Err(ApiError::validation(vec![FieldError::new(
            "national_volunteer_id",
            "required",
        )]));
    };
    let v = volunteer_id(v).map_err(|e| ApiError::validation(vec![e]))?;
    let done =
        sqlx::query("UPDATE users SET national_volunteer_id = ?, updated_at = ? WHERE id = ?")
            .bind(&v)
            .bind(time::now())
            .bind(&id)
            .execute(&state.pool)
            .await?;
    if done.rows_affected() == 0 {
        return Err(ApiError::not_found());
    }
    let mut conn = state.pool.acquire().await?;
    let user = crate::routes::admin_users::load_user(&mut conn, &id)
        .await?
        .ok_or_else(ApiError::not_found)?;
    Ok(Json(user))
}

pub struct Selection {
    pub season: i64,
    pub sector_id: Option<String>,
}

pub async fn load_nests(
    pool: &SqlitePool,
    viewer: &Actor,
    sel: &Selection,
) -> Result<Vec<NestData>, sqlx::Error> {
    let sp = spec::nest();
    let cols: Vec<String> = sp
        .fields
        .iter()
        .map(|f| format!("n.{}", f.name))
        .chain(sp.server_cols.iter().map(|c| format!("n.{c}")))
        .collect();
    let mut qb = sqlx::QueryBuilder::new(format!(
        "SELECT {}, s.name AS sector_name, fc.contact AS farmer_contact_text, au.national_volunteer_id AS author_volunteer,
         (SELECT MAX(o.breeding_index) FROM observations o WHERE o.nest_id = n.id AND o.deleted_at IS NULL) AS observed_index,
         (SELECT u.national_volunteer_id FROM sector_coordinators sc JOIN users u ON u.id = sc.user_id
            WHERE sc.sector_id = n.sector_id AND u.national_volunteer_id IS NOT NULL
            ORDER BY u.pseudonym LIMIT 1) AS coordinator_volunteer
         FROM nests n LEFT JOIN sectors s ON s.id = n.sector_id
         LEFT JOIN nest_farmer_contacts fc ON fc.nest_id = n.id
         LEFT JOIN users au ON au.id = n.author_id
         WHERE n.deleted_at IS NULL AND n.season_year = ",
        cols.join(", ")
    ));
    qb.push_bind(sel.season);
    if let Some(s) = &sel.sector_id {
        qb.push(" AND n.sector_id = ").push_bind(s.clone());
    }
    qb.push(" ORDER BY s.name IS NULL, s.name, n.created_at, n.id");
    let rows = qb.build().fetch_all(pool).await?;
    let csp = spec::chick();
    let mut out = Vec::with_capacity(rows.len());
    for row in &rows {
        let nest = spec::row_json(row, &sp.fields, sp.server_cols);
        let author = nest.get("author_id").and_then(Value::as_str);
        let sector = nest.get("sector_id").and_then(Value::as_str);
        let farmer = if viewer.can_edit(author, sector) {
            row.get::<Option<String>, _>("farmer_contact_text")
        } else {
            None
        };
        let id = nest
            .get("id")
            .and_then(Value::as_str)
            .unwrap_or_default()
            .to_string();
        let chick_rows = sqlx::query(
            "SELECT c.*, u.national_volunteer_id AS ringer FROM nest_chicks c LEFT JOIN users u ON u.id = c.author_id
             WHERE c.nest_id = ? AND c.deleted_at IS NULL
             ORDER BY c.ringed_on IS NULL, c.ringed_on, c.created_at, c.id",
        )
        .bind(&id)
        .fetch_all(pool)
        .await?;
        let ringer = chick_rows
            .iter()
            .filter(|r| {
                r.get::<Option<String>, _>("ring_number")
                    .is_some_and(|x| !x.trim().is_empty())
            })
            .find_map(|r| r.get::<Option<String>, _>("ringer"));
        let chicks = chick_rows
            .iter()
            .map(|r| spec::row_json(r, &csp.fields, &[]))
            .collect();
        out.push(NestData {
            nest,
            sector_name: row.get("sector_name"),
            farmer_contact: farmer,
            author_volunteer: row.get("author_volunteer"),
            ringer_volunteer: ringer,
            coordinator_volunteer: row.get("coordinator_volunteer"),
            observed_index: row.get("observed_index"),
            chicks,
        });
    }
    Ok(out)
}

pub async fn load_days(
    pool: &SqlitePool,
    viewer: &Actor,
    sel: &Selection,
) -> Result<Vec<DayData>, sqlx::Error> {
    let mut qb = sqlx::QueryBuilder::new(
        "SELECT f.day, f.author_id, f.sector_id, f.staff, f.mode, f.km, f.duration_min, f.notes, u.pseudonym
         FROM field_days f LEFT JOIN users u ON u.id = f.author_id
         WHERE f.deleted_at IS NULL AND substr(f.day, 1, 4) = ",
    );
    qb.push_bind(sel.season.to_string());
    if let Some(s) = &sel.sector_id {
        qb.push(" AND f.sector_id = ").push_bind(s.clone());
    }
    qb.push(" ORDER BY f.day, u.pseudonym, f.id");
    let rows = qb.build().fetch_all(pool).await?;
    Ok(rows
        .iter()
        .map(|r| {
            let author: Option<String> = r.get("author_id");
            let sector: Option<String> = r.get("sector_id");
            let notes = if crate::domain::field_days::visible_to(
                viewer,
                author.as_deref(),
                sector.as_deref(),
            ) {
                r.get("notes")
            } else {
                None
            };
            DayData {
                day: r.get("day"),
                author_id: author,
                pseudonym: r.get("pseudonym"),
                staff: r.get::<i64, _>("staff") != 0,
                mode: r.get("mode"),
                km: r.get("km"),
                duration_min: r.get("duration_min"),
                notes,
            }
        })
        .collect())
}

pub enum Export {
    Book(Vec<u8>),
    Zip(Vec<u8>),
}

pub fn build(
    template: &[u8],
    season: i64,
    nests: &[NestData],
    days: &[DayData],
) -> Result<Export, String> {
    let pkg = Package::open(template)?;
    let geo = Geo::read(&pkg)?;
    let books: Vec<Vec<u8>> = nests
        .chunks(SHEETS_PER_BOOK)
        .enumerate()
        .map(|(i, chunk)| {
            let book_days = if i == 0 { days } else { &[] };
            fill::fill(
                &pkg,
                &geo,
                season,
                chunk,
                i * SHEETS_PER_BOOK + 1,
                book_days,
            )
        })
        .collect::<Result<_, _>>()?;
    if books.len() == 1 {
        return Ok(Export::Book(books.into_iter().next().unwrap_or_default()));
    }
    let mut zip = zip::ZipWriter::new(Cursor::new(Vec::new()));
    let opts =
        zip::write::SimpleFileOptions::default().compression_method(zip::CompressionMethod::Stored);
    for (i, b) in books.iter().enumerate() {
        zip.start_file(format!("nids_{season}_{}.xlsx", i + 1), opts)
            .map_err(|e| e.to_string())?;
        zip.write_all(b).map_err(|e| e.to_string())?;
    }
    Ok(Export::Zip(
        zip.finish().map_err(|e| e.to_string())?.into_inner(),
    ))
}

fn attachment(content_type: &str, filename: &str, body: Vec<u8>) -> Response {
    let mut res = (StatusCode::OK, body).into_response();
    let h = res.headers_mut();
    if let Ok(v) = HeaderValue::from_str(content_type) {
        h.insert(header::CONTENT_TYPE, v);
    }
    if let Ok(v) = HeaderValue::from_str(&format!("attachment; filename=\"{filename}\"")) {
        h.insert(header::CONTENT_DISPOSITION, v);
    }
    h.insert(header::CACHE_CONTROL, HeaderValue::from_static("no-store"));
    res
}

async fn nests_xlsx(
    State(state): State<AppState>,
    AuthUser(actor): AuthUser,
    RawQuery(raw): RawQuery,
    Query(p): Query<Params>,
) -> ApiResult<Response> {
    can_export_national_xlsx(&actor)?;
    let season = match int(&p, "season")? {
        Some(y) if (1990..=2100).contains(&y) => y,
        Some(_) => return Err(ApiError::invalid("season", "must be between 1990 and 2100")),
        None => chrono::Datelike::year(&time::paris_date(chrono::Utc::now())).into(),
    };
    let scope = p.get("scope").map(String::as_str).unwrap_or("all");
    let sector_id = match scope {
        "all" => None,
        "sector" => {
            let id = p
                .get("sector_id")
                .filter(|s| !s.is_empty())
                .ok_or_else(|| ApiError::invalid("sector_id", "required with scope=sector"))?;
            let found: Option<String> = sqlx::query_scalar("SELECT id FROM sectors WHERE id = ?")
                .bind(id)
                .fetch_optional(&state.pool)
                .await?;
            Some(found.ok_or_else(ApiError::not_found)?)
        }
        _ => return Err(ApiError::invalid("scope", "must be sector or all")),
    };
    let template = state.national_template;
    let sel = Selection { season, sector_id };
    let nests = load_nests(&state.pool, &actor, &sel).await?;
    if nests.is_empty() {
        return Err(ApiError::code(
            StatusCode::NOT_FOUND,
            "national_export_empty",
        ));
    }
    let days = load_days(&state.pool, &actor, &sel).await?;
    let built = tokio::task::spawn_blocking(move || build(template, season, &nests, &days))
        .await
        .map_err(ApiError::internal)?
        .map_err(ApiError::internal)?;
    let mut conn = state.pool.acquire().await?;
    store::audit(
        &mut conn,
        &actor,
        "export",
        &format!("exports/nests.xlsx?{}", raw.unwrap_or_default()),
    )
    .await?;
    Ok(match built {
        Export::Book(b) => attachment(XLSX_TYPE, &format!("nids_{season}.xlsx"), b),
        Export::Zip(z) => attachment("application/zip", &format!("nids_{season}.zip"), z),
    })
}

pub fn router() -> axum::Router<AppState> {
    use axum::routing::{get, put};
    axum::Router::new()
        .route("/exports/nests.xlsx", get(nests_xlsx))
        .route(
            "/admin/users/{id}/national-volunteer-id",
            put(admin_set_volunteer),
        )
}
