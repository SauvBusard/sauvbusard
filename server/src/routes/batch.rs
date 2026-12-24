use crate::app::AppState;
use crate::auth::extract::{ApiJson, AuthUser};
use crate::domain::actor::{Actor, Role};
use crate::domain::field_days;
use crate::domain::nests::{self, Child};
use crate::domain::observations::{self as obs, Outcome, Precondition};
use crate::domain::reference::NEST_STATUSES;
use crate::domain::spec::{self, Obj, Spec, row_json, valid_id};
use crate::domain::store::{photo_json, video_json};
use crate::error::{ApiError, ApiResult, FieldError};
use crate::routes::util::stale_with_editor;
use crate::trash::{self, Kind};
use axum::Json;
use axum::extract::State;
use axum::http::StatusCode;
use serde_json::{Value, json};
use std::time::Duration;

const MAX_OPERATIONS: usize = 200;
const PER_MINUTE: u32 = 30;
const FIXED: [&str; 4] = ["id", "created_at", "updated_at", "deleted_at"];

fn status_of(e: &ApiError) -> &'static str {
    match (e.status, e.code) {
        (StatusCode::FORBIDDEN, _) => "forbidden",
        (StatusCode::NOT_FOUND, _) => "not_found",
        (_, "stale") => "stale",
        _ => "invalid",
    }
}

async fn record_of(
    state: &AppState,
    actor: &Actor,
    kind: Kind,
    id: &str,
) -> ApiResult<Option<Value>> {
    match kind {
        Kind::Observation => obs::load(state, actor, id, false, true).await,
        Kind::Nest => nests::load_any(state, actor, id).await,
        Kind::Visit => nests::load_child(state, Child::Visit, id, true).await,
        Kind::Chick => nests::load_child(state, Child::Chick, id, true).await,
        Kind::FieldDay => match field_days::view_for(state, actor, id, true).await {
            Ok(v) => Ok(Some(v)),
            Err(e) if e.status.is_server_error() => Err(e),
            Err(_) => Ok(None),
        },
        Kind::Photo | Kind::Video => {
            let row = sqlx::query(sqlx::AssertSqlSafe(format!(
                "SELECT * FROM {} WHERE id = ?",
                kind.table()
            )))
            .bind(id)
            .fetch_optional(&state.pool)
            .await?;
            Ok(row.map(|r| {
                if kind == Kind::Photo {
                    photo_json(&r)
                } else {
                    video_json(&r, actor, &state.signer)
                }
            }))
        }
    }
}

fn child_of(kind: Kind) -> Option<Child> {
    match kind {
        Kind::Visit => Some(Child::Visit),
        Kind::Chick => Some(Child::Chick),
        _ => None,
    }
}

fn spec_of(kind: Kind) -> Option<&'static Spec> {
    match kind {
        Kind::Observation => Some(spec::observation()),
        Kind::Nest => Some(spec::nest()),
        Kind::Visit => Some(spec::visit()),
        Kind::Chick => Some(spec::chick()),
        Kind::FieldDay => Some(spec::field_day()),
        _ => None,
    }
}

fn kind_of(op: &Value) -> Kind {
    op.get("type")
        .and_then(Value::as_str)
        .and_then(Kind::parse)
        .unwrap_or(Kind::Observation)
}

fn changes_of(op: &Value) -> ApiResult<Obj> {
    op.get("changes")
        .and_then(Value::as_object)
        .cloned()
        .ok_or_else(|| ApiError::invalid("changes", "required object"))
}

async fn write(
    state: &AppState,
    actor: &Actor,
    kind: Kind,
    body: Value,
    pre: Option<&Precondition>,
) -> ApiResult<Outcome> {
    let (_, outcome) = match kind {
        Kind::Observation => obs::write_with(state, actor, &body, pre).await?,
        Kind::Nest => nests::write_with(state, actor, &body, None, pre).await?,
        Kind::Visit => nests::write_child_with(state, actor, Child::Visit, &body, pre).await?,
        Kind::Chick => nests::write_child_with(state, actor, Child::Chick, &body, pre).await?,
        Kind::FieldDay => field_days::write_with(state, actor, &body, pre).await?,
        Kind::Photo | Kind::Video => return Err(media_only()),
    };
    Ok(outcome)
}

fn media_only() -> ApiError {
    ApiError::invalid(
        "type",
        "photos and videos accept only delete, restore and purge",
    )
}

async fn create(
    state: &AppState,
    actor: &Actor,
    kind: Kind,
    id: &str,
    op: &Value,
) -> ApiResult<(&'static str, Option<Value>)> {
    let mut changes = changes_of(op)?;
    match changes.get("id").and_then(Value::as_str) {
        None => {
            changes.insert("id".into(), json!(id));
        }
        Some(c) if c == id => {}
        Some(_) => {
            return Err(ApiError::invalid(
                "changes.id",
                "must equal the operation id",
            ));
        }
    }
    write(state, actor, kind, Value::Object(changes), None).await?;
    Ok(("applied", record_of(state, actor, kind, id).await?))
}

async fn update(
    state: &AppState,
    actor: &Actor,
    kind: Kind,
    id: &str,
    op: &Value,
) -> ApiResult<(&'static str, Option<Value>)> {
    let Some(sp) = spec_of(kind) else {
        return Err(media_only());
    };
    let pre = op
        .get("if_match")
        .and_then(Value::as_str)
        .and_then(Precondition::parse)
        .ok_or_else(|| ApiError::invalid("if_match", "required for update"))?;
    let changes = changes_of(op)?;
    let extra = if kind == Kind::Nest {
        "farmer_contact"
    } else {
        ""
    };
    let unknown: Vec<FieldError> = changes
        .keys()
        .filter(|k| {
            FIXED.contains(&k.as_str())
                || (k.as_str() != extra && !sp.fields.iter().any(|f| f.name == k.as_str()))
        })
        .map(|k| FieldError::new(format!("changes.{k}"), "not an editable field"))
        .collect();
    if !unknown.is_empty() {
        return Err(ApiError::validation(unknown));
    }
    let row = sqlx::query(sqlx::AssertSqlSafe(format!(
        "SELECT * FROM {} WHERE id = ?",
        sp.table
    )))
    .bind(id)
    .fetch_optional(&state.pool)
    .await?;
    let Some(row) = row else {
        return Err(ApiError::not_found());
    };
    if sqlx::Row::get::<Option<String>, _>(&row, "deleted_at").is_some() {
        return Err(ApiError::not_found());
    }
    let mut merged = row_json(&row, &sp.fields, &[]);
    merged.extend(changes);
    match write(state, actor, kind, Value::Object(merged), Some(&pre)).await? {
        Outcome::Applied => Ok(("applied", record_of(state, actor, kind, id).await?)),
        Outcome::Stale => Ok(("stale", record_of(state, actor, kind, id).await?)),
    }
}

async fn apply(
    state: &AppState,
    actor: &Actor,
    op: &Value,
) -> ApiResult<(&'static str, Option<Value>)> {
    let kind = op
        .get("type")
        .and_then(Value::as_str)
        .and_then(Kind::parse)
        .ok_or_else(|| ApiError::invalid("type", "unknown type"))?;
    let id = op
        .get("id")
        .and_then(Value::as_str)
        .filter(|i| valid_id(i))
        .ok_or_else(|| ApiError::invalid("id", "must be a lowercase UUID"))?;
    let name = op.get("op").and_then(Value::as_str).unwrap_or_default();
    match name {
        "create" => create(state, actor, kind, id, op).await,
        "update" => update(state, actor, kind, id, op).await,
        "delete" => {
            match kind {
                Kind::Observation => obs::soft_delete(state, actor, id).await?,
                Kind::Nest => nests::soft_delete(state, actor, id).await?,
                Kind::Visit | Kind::Chick => {
                    let child = child_of(kind).expect("child kind");
                    nests::soft_delete_child(state, actor, child, id).await?
                }
                Kind::FieldDay => field_days::soft_delete(state, actor, id).await?,
                Kind::Photo | Kind::Video => {
                    trash::soft_delete_media(state, actor, kind, id).await?
                }
            }
            Ok(("applied", record_of(state, actor, kind, id).await?))
        }
        "restore" => {
            trash::restore(state, actor, kind, id).await?;
            Ok(("applied", record_of(state, actor, kind, id).await?))
        }
        "purge" => {
            trash::purge_now(state, actor, kind, id).await?;
            Ok(("applied", None))
        }
        "transition" => {
            if kind != Kind::Nest {
                return Err(ApiError::invalid("type", "transition applies to nests"));
            }
            let to = op
                .get("to_status")
                .and_then(Value::as_str)
                .unwrap_or_default();
            let note = match op.get("note") {
                None | Some(Value::Null) => None,
                Some(Value::String(n)) if n.chars().count() <= 256 => Some(n.clone()),
                Some(_) => return Err(ApiError::invalid("note", "at most 256 characters")),
            };
            if !NEST_STATUSES.iter().any(|(c, _)| *c == to) {
                return Err(ApiError::invalid("to_status", "unknown status"));
            }
            let pre = op
                .get("if_match")
                .and_then(Value::as_str)
                .map(|m| {
                    Precondition::parse(m)
                        .ok_or_else(|| ApiError::invalid("if_match", "expected an updated_at"))
                })
                .transpose()?;
            let outcome = nests::transition(state, actor, id, to, note, pre.as_ref()).await?;
            let record = record_of(state, actor, kind, id).await?;
            Ok((
                if matches!(outcome, Outcome::Stale) {
                    "stale"
                } else {
                    "applied"
                },
                record,
            ))
        }
        _ => Err(ApiError::invalid("op", "unknown operation")),
    }
}

pub async fn batch(
    State(state): State<AppState>,
    AuthUser(actor): AuthUser,
    ApiJson(body): ApiJson<Value>,
) -> ApiResult<Json<Value>> {
    actor.require_grade(Role::ConfirmedObserver)?;
    state
        .limiter
        .check(
            &format!("batch:{}", actor.id),
            PER_MINUTE,
            Duration::from_secs(60),
        )
        .map_err(ApiError::rate_limited)?;
    let ops = body
        .get("operations")
        .and_then(Value::as_array)
        .filter(|o| !o.is_empty() && o.len() <= MAX_OPERATIONS)
        .ok_or_else(|| ApiError::invalid("operations", "between 1 and 200 operations"))?;
    let mut results = Vec::with_capacity(ops.len());
    for (index, op) in ops.iter().enumerate() {
        let id = op.get("id").and_then(Value::as_str).unwrap_or_default();
        match apply(&state, &actor, op).await {
            Ok((status, record)) => {
                let mut r = json!({ "index": index, "id": id, "status": status });
                if let Some(rec) = record {
                    if status == "stale"
                        && let Some(sp) = spec_of(kind_of(op))
                    {
                        let e = stale_with_editor(&state, &actor, &None, sp.table, id, rec.clone())
                            .await?;
                        let mut problem = e.problem();
                        if let Some(o) = problem.as_object_mut() {
                            o.remove("server_record");
                        }
                        r["error"] = problem;
                    }
                    r["record"] = rec;
                }
                results.push(r);
            }
            Err(e) if e.status.is_server_error() => return Err(e),
            Err(e) => results.push(json!({
                "index": index,
                "id": id,
                "status": status_of(&e),
                "error": e.problem(),
            })),
        }
    }
    Ok(Json(json!({ "results": results })))
}
