mod queries;

use crate::app::AppState;
use crate::auth::extract::AuthUser;
use crate::domain::actor::Role;
use crate::error::{ApiError, ApiResult};
use crate::routes::util::{Params, int, species, uuid_param};
use axum::Json;
use axum::Router;
use axum::extract::{Query, State};
use axum::routing::get;
use queries::Filter;
use serde_json::Value;
use std::collections::HashMap;
use std::future::Future;
use std::sync::{LazyLock, Mutex};
use std::time::{Duration, Instant};

const TTL: Duration = Duration::from_secs(600);
const MAX_ENTRIES: usize = 512;

static CACHE: LazyLock<Mutex<HashMap<String, (Instant, Value)>>> =
    LazyLock::new(|| Mutex::new(HashMap::new()));

pub fn clear_cache() {
    CACHE.lock().unwrap_or_else(|e| e.into_inner()).clear();
}

fn cache_key(state: &AppState, name: &str, p: &Params) -> String {
    let mut pairs: Vec<_> = p.iter().collect();
    pairs.sort();
    let query: Vec<String> = pairs.iter().map(|(k, v)| format!("{k}={v}")).collect();
    format!("{}|{name}|{}", state.config.database_url, query.join("&"))
}

async fn cached<F, Fut>(
    state: &AppState,
    name: &str,
    p: &Params,
    compute: F,
) -> ApiResult<Json<Value>>
where
    F: FnOnce() -> Fut,
    Fut: Future<Output = Result<Value, sqlx::Error>>,
{
    let key = cache_key(state, name, p);
    {
        let cache = CACHE.lock().unwrap_or_else(|e| e.into_inner());
        if let Some((at, v)) = cache.get(&key)
            && at.elapsed() < TTL
        {
            return Ok(Json(v.clone()));
        }
    }
    let value = compute().await?;
    let mut cache = CACHE.lock().unwrap_or_else(|e| e.into_inner());
    if cache.len() >= MAX_ENTRIES {
        cache.retain(|_, (at, _)| at.elapsed() < TTL);
        if cache.len() >= MAX_ENTRIES {
            cache.clear();
        }
    }
    cache.insert(key, (Instant::now(), value.clone()));
    Ok(Json(value))
}

async fn filter(s: &AppState, p: &Params) -> ApiResult<Filter> {
    let territory = match p.get("territory").map(String::as_str) {
        None | Some("in") => Some(true),
        Some("out") => Some(false),
        Some("all") => None,
        Some(_) => return Err(ApiError::invalid("territory", "must be in, out or all")),
    };
    let territory = match territory {
        Some(inside) => {
            let mut conn = s.pool.acquire().await?;
            Some((crate::domain::territory::active(&mut conn).await?, inside))
        }
        None => None,
    };
    Ok(Filter {
        territory,
        year: int(p, "year")?,
        species: species(p)?,
        region: p.get("region").cloned(),
        departement: p.get("departement").cloned(),
        sector_id: p.get("sector_id").cloned(),
    })
}

async fn summary(
    State(s): State<AppState>,
    _: AuthUser,
    Query(p): Query<Params>,
) -> ApiResult<Json<Value>> {
    let f = filter(&s, &p).await?;
    cached(&s, "summary", &p, || queries::summary(&s.pool, f)).await
}

async fn areas(
    State(s): State<AppState>,
    _: AuthUser,
    Query(p): Query<Params>,
) -> ApiResult<Json<Value>> {
    let level = match p.get("level").map(String::as_str) {
        Some("region") => queries::Level::Region,
        Some("departement") => queries::Level::Departement,
        Some(_) => return Err(ApiError::invalid("level", "must be region or departement")),
        None => return Err(ApiError::invalid("level", "required")),
    };
    let f = Filter {
        departement: None,
        sector_id: None,
        ..filter(&s, &p).await?
    };
    cached(&s, "areas", &p, || queries::areas(&s.pool, f, level)).await
}

async fn years(
    State(s): State<AppState>,
    _: AuthUser,
    Query(p): Query<Params>,
) -> ApiResult<Json<Value>> {
    let f = Filter {
        year: None,
        sector_id: None,
        ..filter(&s, &p).await?
    };
    cached(&s, "years", &p, || queries::years(&s.pool, f)).await
}

async fn phenology(
    State(s): State<AppState>,
    _: AuthUser,
    Query(p): Query<Params>,
) -> ApiResult<Json<Value>> {
    let f = Filter {
        sector_id: None,
        ..filter(&s, &p).await?
    };
    cached(&s, "phenology", &p, || queries::phenology(&s.pool, f)).await
}

async fn habitats(
    State(s): State<AppState>,
    _: AuthUser,
    Query(p): Query<Params>,
) -> ApiResult<Json<Value>> {
    let f = Filter {
        sector_id: None,
        ..filter(&s, &p).await?
    };
    cached(&s, "habitats", &p, || {
        queries::breakdown(&s.pool, f, "habitat")
    })
    .await
}

async fn protections(
    State(s): State<AppState>,
    _: AuthUser,
    Query(p): Query<Params>,
) -> ApiResult<Json<Value>> {
    let f = Filter {
        sector_id: None,
        ..filter(&s, &p).await?
    };
    cached(&s, "protections", &p, || {
        queries::breakdown(&s.pool, f, "protection_method")
    })
    .await
}

async fn effort(
    State(s): State<AppState>,
    _: AuthUser,
    Query(p): Query<Params>,
) -> ApiResult<Json<Value>> {
    let f = Filter {
        species: Vec::new(),
        sector_id: None,
        ..filter(&s, &p).await?
    };
    cached(&s, "effort", &p, || queries::effort(&s.pool, f)).await
}

async fn field_days(
    State(s): State<AppState>,
    AuthUser(actor): AuthUser,
    Query(p): Query<Params>,
) -> ApiResult<Json<Value>> {
    let own_sectors = match actor.role {
        Role::Admin => {
            actor.require_admin_session()?;
            None
        }
        Role::DataManager => None,
        Role::ConfirmedObserver if !actor.sectors.is_empty() => Some(actor.sectors.clone()),
        _ => return Err(ApiError::forbidden("forbidden")),
    };
    Ok(Json(
        queries::field_days(
            &s.pool,
            int(&p, "year")?,
            uuid_param(&p, "sector_id")?,
            own_sectors.as_deref(),
        )
        .await?,
    ))
}

pub fn router() -> Router<AppState> {
    Router::new()
        .route("/stats/summary", get(summary))
        .route("/stats/areas", get(areas))
        .route("/stats/years", get(years))
        .route("/stats/phenology", get(phenology))
        .route("/stats/habitats", get(habitats))
        .route("/stats/protections", get(protections))
        .route("/stats/effort", get(effort))
        .route("/stats/field-days", get(field_days))
}
