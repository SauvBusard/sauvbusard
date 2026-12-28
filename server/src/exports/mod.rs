pub mod national;
pub mod public;

use crate::app::AppState;
use crate::auth::extract::AuthUser;
use crate::domain::actor::{Actor, Role};
use crate::domain::field_days;
use crate::domain::store;
use crate::error::{ApiError, ApiResult};
use crate::routes::util::{Params, flag, int, species};
use axum::Router;
use axum::extract::{Query, RawQuery, State};
use axum::http::{HeaderValue, StatusCode, header};
use axum::response::{IntoResponse, Response};
use axum::routing::get;
use public::{NestFilter, ObsFilter};
use sqlx::Row;

pub fn salt(state: &AppState) -> ApiResult<&str> {
    state
        .config
        .snapshot_salt
        .as_deref()
        .filter(|s| !s.is_empty())
        .ok_or_else(|| {
            ApiError::code(StatusCode::SERVICE_UNAVAILABLE, "unavailable")
                .detail("SNAPSHOT_SALT is not configured")
        })
}

fn attachment(content_type: &'static str, filename: &str, body: Vec<u8>) -> Response {
    let mut res = (StatusCode::OK, body).into_response();
    let headers = res.headers_mut();
    headers.insert(header::CONTENT_TYPE, HeaderValue::from_static(content_type));
    if let Ok(v) = HeaderValue::from_str(&format!("attachment; filename=\"{filename}\"")) {
        headers.insert(header::CONTENT_DISPOSITION, v);
    }
    res
}

async fn record(state: &AppState, actor: &Actor, file: &str, raw: Option<String>) -> ApiResult<()> {
    let mut conn = state.pool.acquire().await?;
    let query = raw.unwrap_or_default();
    store::audit(
        &mut conn,
        actor,
        "export",
        &format!("exports/{file}?{query}"),
    )
    .await?;
    Ok(())
}

fn public_bound(p: &Params, key: &str) -> ApiResult<Option<chrono::NaiveDate>> {
    p.get(key)
        .map(|s| {
            public::public_date(s)
                .ok_or_else(|| ApiError::invalid(key, "expected a date or an RFC 3339 timestamp"))
        })
        .transpose()
}

fn obs_filter(p: &Params) -> ApiResult<ObsFilter> {
    Ok(ObsFilter {
        species: species(p)?,
        from: public_bound(p, "from")?,
        to: public_bound(p, "to")?,
        region: p.get("region").cloned(),
        departement: p.get("departement").cloned(),
    })
}

async fn observations_csv(
    State(state): State<AppState>,
    AuthUser(actor): AuthUser,
    RawQuery(raw): RawQuery,
    Query(p): Query<Params>,
) -> ApiResult<Response> {
    actor.require_grade(Role::DataManager)?;
    let filter = obs_filter(&p)?;
    let salt = salt(&state)?;
    let rows = spreadsheet_safe(public::observations(&state.pool, salt, &filter).await?);
    record(&state, &actor, "observations.csv", raw).await?;
    Ok(attachment(
        "text/csv; charset=utf-8",
        "observations.csv",
        public::csv_bytes(&public::OBS_COLUMNS, &rows),
    ))
}

async fn observations_geojson(
    State(state): State<AppState>,
    AuthUser(actor): AuthUser,
    RawQuery(raw): RawQuery,
    Query(p): Query<Params>,
) -> ApiResult<Response> {
    actor.require_grade(Role::DataManager)?;
    let filter = obs_filter(&p)?;
    let salt = salt(&state)?;
    let rows = public::observations(&state.pool, salt, &filter).await?;
    record(&state, &actor, "observations.geojson", raw).await?;
    Ok(attachment(
        "application/geo+json",
        "observations.geojson",
        public::observations_geojson(&rows),
    ))
}

async fn nests_csv(
    State(state): State<AppState>,
    AuthUser(actor): AuthUser,
    RawQuery(raw): RawQuery,
    Query(p): Query<Params>,
) -> ApiResult<Response> {
    let exact = flag(&p, "exact")?;
    let mut filter = NestFilter {
        year: int(&p, "year")?,
        species: species(&p)?,
        region: p.get("region").cloned(),
        departement: p.get("departement").cloned(),
        sector_id: p.get("sector_id").cloned(),
        nest_id: None,
    };
    if exact && p.contains_key("nest_id") {
        let id = &p["nest_id"];
        let found: Option<String> =
            sqlx::query_scalar("SELECT id FROM nests WHERE id = ? AND deleted_at IS NULL")
                .bind(id)
                .fetch_optional(&state.pool)
                .await?;
        filter.nest_id = Some(found.ok_or_else(ApiError::not_found)?);
    } else if !(exact && actor.coordinates(filter.sector_id.as_deref())) {
        actor.require_grade(Role::DataManager)?;
    }
    let salt = salt(&state)?;
    let rows = spreadsheet_safe(public::nests(&state.pool, salt, &filter, exact).await?);
    record(&state, &actor, "nests.csv", raw).await?;
    Ok(attachment(
        "text/csv; charset=utf-8",
        "nests.csv",
        public::csv_bytes(&public::nest_columns(exact), &rows),
    ))
}

const FIELD_DAY_COLUMNS: [&str; 9] = [
    "day",
    "pseudonym",
    "status",
    "sector",
    "mode",
    "km",
    "counted_km",
    "hours",
    "notes",
];

fn decimal_hours(minutes: i64) -> String {
    let text = format!("{:.2}", minutes as f64 / 60.0);
    text.trim_end_matches('0').trim_end_matches('.').to_string()
}

fn safe_cell(text: String) -> String {
    if text.starts_with(['=', '+', '-', '@', '\t', '\r']) {
        format!("'{text}")
    } else {
        text
    }
}

fn spreadsheet_safe(rows: Vec<public::Cells>) -> Vec<public::Cells> {
    rows.into_iter()
        .map(|row| {
            row.into_iter()
                .map(|v| match v {
                    serde_json::Value::String(s) if s.parse::<f64>().is_err() => {
                        safe_cell(s).into()
                    }
                    other => other,
                })
                .collect()
        })
        .collect()
}

async fn field_days_csv(
    State(state): State<AppState>,
    AuthUser(actor): AuthUser,
    RawQuery(raw): RawQuery,
    Query(p): Query<Params>,
) -> ApiResult<Response> {
    let query = crate::routes::field_days::query_of(&p)?;
    let mut conn = state.pool.acquire().await?;
    let found = field_days::fetch(&mut conn, &actor, &query, true).await?;
    let rows: Vec<Vec<serde_json::Value>> = found
        .iter()
        .map(|r| {
            let km: i64 = r.get("km");
            let mode: String = r.get("mode");
            let minutes: Option<i64> = r.get("duration_min");
            vec![
                r.get::<String, _>("day").into(),
                safe_cell(
                    r.get::<Option<String>, _>("author_pseudonym")
                        .unwrap_or_default(),
                )
                .into(),
                if r.get::<i64, _>("staff") != 0 {
                    "salarie"
                } else {
                    "benevole"
                }
                .into(),
                safe_cell(
                    r.get::<Option<String>, _>("sector_name")
                        .unwrap_or_default(),
                )
                .into(),
                mode.clone().into(),
                km.into(),
                field_days::counted_km(&mode, km).into(),
                minutes.map(decimal_hours).unwrap_or_default().into(),
                safe_cell(r.get::<String, _>("notes")).into(),
            ]
        })
        .collect();
    drop(conn);
    record(&state, &actor, "field-days.csv", raw).await?;
    Ok(attachment(
        "text/csv; charset=utf-8",
        "field-days.csv",
        public::csv_bytes(&FIELD_DAY_COLUMNS, &rows),
    ))
}

pub fn router() -> Router<AppState> {
    Router::new()
        .route("/exports/observations.csv", get(observations_csv))
        .route("/exports/observations.geojson", get(observations_geojson))
        .route("/exports/nests.csv", get(nests_csv))
        .route("/exports/field-days.csv", get(field_days_csv))
        .merge(national::router())
}
