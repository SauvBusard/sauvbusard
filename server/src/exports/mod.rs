pub mod public;

use crate::app::AppState;
use crate::auth::extract::AuthUser;
use crate::domain::actor::{Actor, Role};
use crate::domain::store;
use crate::error::{ApiError, ApiResult};
use crate::routes::util::{Params, flag, int, species};
use axum::Router;
use axum::extract::{Query, RawQuery, State};
use axum::http::{HeaderValue, StatusCode, header};
use axum::response::{IntoResponse, Response};
use axum::routing::get;
use public::{NestFilter, ObsFilter};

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
    let filter = obs_filter(&p)?;
    let salt = salt(&state)?;
    let rows = public::observations(&state.pool, state.blur_grid(), salt, &filter).await?;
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
    let filter = obs_filter(&p)?;
    let salt = salt(&state)?;
    let rows = public::observations(&state.pool, state.blur_grid(), salt, &filter).await?;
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
        sectors: None,
        nest_id: None,
    };
    let viewer = if exact {
        match actor.role {
            Role::Observer => return Err(ApiError::forbidden("forbidden")),
            Role::Coordinator => filter.sectors = Some(actor.sectors.clone()),
            Role::Admin => actor.require_admin_session()?,
        }
        if let Some(id) = p.get("nest_id") {
            let sector: Option<Option<String>> = sqlx::query_scalar(
                "SELECT sector_id FROM nests WHERE id = ? AND deleted_at IS NULL",
            )
            .bind(id)
            .fetch_optional(&state.pool)
            .await?;
            let sector = sector.ok_or_else(ApiError::not_found)?;
            if !actor.privileged_on(sector.as_deref()) {
                return Err(ApiError::forbidden("forbidden"));
            }
            filter.nest_id = Some(id.clone());
        }
        actor.clone()
    } else {
        Actor::anonymous()
    };
    let salt = salt(&state)?;
    let rows = public::nests(
        &state.pool,
        &viewer,
        state.blur_grid(),
        salt,
        &filter,
        exact,
    )
    .await?;
    if exact {
        let mut conn = state.pool.acquire().await?;
        store::audit(&mut conn, &viewer, "export", &raw.unwrap_or_default()).await?;
        if let Some(id) = &filter.nest_id {
            store::audit(&mut conn, &viewer, "nest", id).await?;
        }
    } else {
        record(&state, &actor, "nests.csv", raw).await?;
    }
    Ok(attachment(
        "text/csv; charset=utf-8",
        "nests.csv",
        public::csv_bytes(&public::nest_columns(exact), &rows),
    ))
}

pub fn router() -> Router<AppState> {
    Router::new()
        .route("/exports/observations.csv", get(observations_csv))
        .route("/exports/observations.geojson", get(observations_geojson))
        .route("/exports/nests.csv", get(nests_csv))
}
