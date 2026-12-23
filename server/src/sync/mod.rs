use crate::app::AppState;
use crate::auth::extract::{ApiJson, AuthUser};
use crate::db;
use crate::domain::actor::Actor;
use crate::domain::field_days;
use crate::domain::nests::{self, Child};
use crate::domain::observations::{self, Outcome};
use crate::error::{ApiError, ApiResult};
use crate::routes::util::{Params, limit};
use axum::Json;
use axum::extract::{Query, State};
use axum::http::StatusCode;
use base64::Engine;
use base64::engine::general_purpose::URL_SAFE_NO_PAD;
use serde_json::{Value, json};
use sqlx::Row;

pub const MAX_PUSH: usize = 200;

fn encode(seq: i64) -> String {
    URL_SAFE_NO_PAD.encode(seq.to_string())
}

fn decode(c: &str) -> ApiResult<i64> {
    URL_SAFE_NO_PAD
        .decode(c)
        .ok()
        .and_then(|b| String::from_utf8(b).ok())
        .and_then(|s| s.parse::<i64>().ok())
        .filter(|n| *n >= 0)
        .ok_or_else(|| ApiError::invalid("cursor", "invalid cursor"))
}

pub async fn pull(
    State(state): State<AppState>,
    AuthUser(actor): AuthUser,
    Query(p): Query<Params>,
) -> ApiResult<Json<Value>> {
    let lim = limit(&p, 500, 1000)?;
    let cursor = p.get("cursor").map(|c| decode(c)).transpose()?;
    let mut tx = state.pool.begin().await?;
    if let Some(c) = cursor {
        let purged: i64 =
            sqlx::query_scalar("SELECT purged_through_seq FROM sync_purge WHERE id = 1")
                .fetch_one(&mut *tx)
                .await?;
        if c < purged {
            return Err(ApiError::code(StatusCode::GONE, "cursor_expired"));
        }
    }
    let after = cursor.unwrap_or(0);
    let counter = db::current_seq(&mut tx).await?;
    let mut all: Vec<(i64, &'static str, Value)> = Vec::new();

    let rows = sqlx::query(sqlx::AssertSqlSafe(format!(
        "{} WHERE o.author_id = ? AND o.seq > ? ORDER BY o.seq LIMIT ?",
        observations::SELECT
    )))
    .bind(&actor.id)
    .bind(after)
    .bind(lim + 1)
    .fetch_all(&mut *tx)
    .await?;
    let views = observations::view_rows(&mut tx, &rows, &actor, false, &state.signer).await?;
    for (r, v) in rows.iter().zip(views) {
        all.push((r.get("seq"), "observations", v));
    }
    let rows = sqlx::query(sqlx::AssertSqlSafe(format!(
        "{} WHERE n.author_id = ? AND n.seq > ? ORDER BY n.seq LIMIT ?",
        nests::SELECT
    )))
    .bind(&actor.id)
    .bind(after)
    .bind(lim + 1)
    .fetch_all(&mut *tx)
    .await?;
    let views = nests::view_rows(&mut tx, &rows, &actor, &state.signer).await?;
    for (r, v) in rows.iter().zip(views) {
        all.push((r.get("seq"), "nests", v));
    }
    for (table, key, chick) in [
        ("nest_visits", "nest_visits", false),
        ("nest_chicks", "nest_chicks", true),
    ] {
        let rows = sqlx::query(sqlx::AssertSqlSafe(format!(
            "SELECT * FROM {table} WHERE author_id = ? AND seq > ? ORDER BY seq LIMIT ?"
        )))
        .bind(&actor.id)
        .bind(after)
        .bind(lim + 1)
        .fetch_all(&mut *tx)
        .await?;
        for r in &rows {
            let v = if chick {
                nests::chick_json(r)
            } else {
                nests::visit_json(r)
            };
            all.push((r.get("seq"), key, v));
        }
    }
    for (seq, v) in crate::routes::field_days::pulled(&mut tx, &actor.id, after, lim + 1).await? {
        all.push((seq, "field_days", v));
    }
    all.sort_by_key(|(seq, _, _)| *seq);
    let has_more = all.len() as i64 > lim;
    all.truncate(lim as usize);
    let next = if has_more {
        all.last().map_or(after, |(s, _, _)| *s)
    } else {
        counter.max(after)
    };
    let mut out = json!({ "observations": [], "nests": [], "nest_visits": [], "nest_chicks": [], "field_days": [] });
    for (_, key, v) in all {
        out[key].as_array_mut().expect("array").push(v);
    }
    out["next_cursor"] = Value::String(encode(next));
    out["has_more"] = Value::Bool(has_more);
    Ok(Json(out))
}

fn records<'a>(body: &'a Value, key: &str) -> ApiResult<&'a [Value]> {
    match body.get(key) {
        None | Some(Value::Null) => Ok(&[]),
        Some(Value::Array(a)) => Ok(a),
        Some(_) => Err(ApiError::invalid(key, "must be an array")),
    }
}

async fn record_view(state: &AppState, actor: &Actor, entity: &str, id: &str) -> ApiResult<Value> {
    let found = match entity {
        "observation" => observations::load(state, actor, id, false, true).await?,
        "nest" => nests::load_any(state, actor, id).await?,
        "nest_visit" => nests::load_child(state, Child::Visit, id, true).await?,
        "field_day" => field_days::view_for(state, actor, id, true).await.ok(),
        _ => nests::load_child(state, Child::Chick, id, true).await?,
    };
    found.ok_or_else(ApiError::not_found)
}

pub async fn push(
    State(state): State<AppState>,
    AuthUser(actor): AuthUser,
    ApiJson(body): ApiJson<Value>,
) -> ApiResult<Json<Value>> {
    if !body.is_object() {
        return Err(ApiError::invalid("body", "must be a JSON object"));
    }
    let groups = [
        ("nest", records(&body, "nests")?),
        ("observation", records(&body, "observations")?),
        ("nest_visit", records(&body, "nest_visits")?),
        ("nest_chick", records(&body, "nest_chicks")?),
        ("field_day", records(&body, "field_days")?),
    ];
    if groups.iter().map(|(_, g)| g.len()).sum::<usize>() > MAX_PUSH {
        return Err(ApiError::too_large());
    }
    let mut results = Vec::new();
    for (entity, items) in groups {
        for raw in items {
            let raw_id = raw
                .get("id")
                .and_then(Value::as_str)
                .unwrap_or_default()
                .to_string();
            let written = match entity {
                "nest" => nests::write(&state, &actor, raw, None).await,
                "observation" => observations::write(&state, &actor, raw).await,
                "nest_visit" => nests::write_child(&state, &actor, Child::Visit, raw).await,
                "field_day" => field_days::write(&state, &actor, raw).await,
                _ => nests::write_child(&state, &actor, Child::Chick, raw).await,
            };
            match written {
                Ok((id, outcome)) => {
                    let status = if matches!(outcome, Outcome::Applied) {
                        "applied"
                    } else {
                        "stale"
                    };
                    let record = record_view(&state, &actor, entity, &id).await?;
                    results.push(json!({ "entity": entity, "id": id, "status": status, "server_record": record }));
                }
                Err(e) if e.status == StatusCode::FORBIDDEN => {
                    results.push(json!({ "entity": entity, "id": raw_id, "status": "forbidden", "error": e.problem() }));
                }
                Err(e) if e.status.is_server_error() => return Err(e),
                Err(e) => {
                    results.push(json!({ "entity": entity, "id": raw_id, "status": "invalid", "error": e.problem() }));
                }
            }
        }
    }
    sqlx::query("UPDATE users SET last_sync_at = ? WHERE id = ?")
        .bind(state.clock.stamp())
        .bind(&actor.id)
        .execute(&state.pool)
        .await?;
    Ok(Json(json!({ "results": results })))
}
