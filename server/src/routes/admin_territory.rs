use super::util::Params;
use crate::app::AppState;
use crate::auth::accounts::admin_event;
use crate::auth::extract::{ApiJson, AuthUser};
use crate::domain::territory;
use crate::error::{ApiError, ApiResult, FieldError};
use axum::Json;
use axum::extract::{Query, State};
use serde::Deserialize;
use serde_json::{Value, json};

#[derive(Deserialize)]
pub struct Req {
    departements: Vec<String>,
}

fn clean(codes: Vec<String>) -> ApiResult<Vec<String>> {
    let mut out: Vec<String> = Vec::new();
    for c in codes {
        if !territory::is_known(&c) {
            return Err(ApiError::validation(vec![FieldError::new(
                "departements",
                format!("unknown département {c}"),
            )]));
        }
        if !out.contains(&c) {
            out.push(c);
        }
    }
    if out.is_empty() {
        return Err(ApiError::invalid(
            "departements",
            "at least one département is required",
        ));
    }
    out.sort();
    Ok(out)
}

async fn view(
    conn: &mut sqlx::SqliteConnection,
    codes: &[String],
    current: &[String],
) -> ApiResult<Value> {
    let (nests, observations) = territory::outside_counts(conn, codes).await?;
    let mut v = territory::payload(codes);
    v["outside"] = json!({ "nests": nests, "observations": observations });
    v["current"] = territory::payload(current);
    Ok(v)
}

pub async fn get(
    State(state): State<AppState>,
    AuthUser(actor): AuthUser,
    Query(p): Query<Params>,
) -> ApiResult<Json<Value>> {
    actor.require_admin_session()?;
    let mut conn = state.pool.acquire().await?;
    let current = territory::active(&mut conn).await?;
    let candidate = match p.get("departements") {
        Some(s) => clean(s.split(',').map(|c| c.trim().to_string()).collect())?,
        None => current.clone(),
    };
    Ok(Json(view(&mut conn, &candidate, &current).await?))
}

pub async fn put(
    State(state): State<AppState>,
    AuthUser(actor): AuthUser,
    ApiJson(req): ApiJson<Req>,
) -> ApiResult<Json<Value>> {
    actor.require_admin_session()?;
    let codes = clean(req.departements)?;
    let mut tx = state.pool.begin_with("BEGIN IMMEDIATE").await?;
    let before = territory::active(&mut tx).await?;
    sqlx::query("INSERT OR REPLACE INTO server_state (key, value) VALUES (?, ?)")
        .bind(territory::KEY)
        .bind(serde_json::to_string(&codes).map_err(ApiError::internal)?)
        .execute(&mut *tx)
        .await?;
    let (nests, observations) = territory::outside_counts(&mut tx, &codes).await?;
    admin_event(
        &mut tx,
        (&actor.id, &actor.pseudonym),
        "territory_updated",
        ("territory", "territory"),
        &json!({
            "from": before,
            "to": codes,
            "outside_nests": nests,
            "outside_observations": observations,
        }),
        &state.clock.stamp(),
    )
    .await?;
    let out = view(&mut tx, &codes, &codes).await?;
    tx.commit().await?;
    crate::stats::clear_cache();
    Ok(Json(out))
}
