use super::util::*;
use crate::app::AppState;
use crate::auth::extract::{ApiJson, AuthUser};
use crate::domain::spec::valid_id;
use crate::error::{ApiError, ApiResult};
use crate::history::labels::paris_bound;
use crate::history::{self, BulkRequest, FeedFilter};
use crate::trash::Kind;
use axum::Json;
use axum::Router;
use axum::body::Bytes;
use axum::extract::{Path, Query, State};
use axum::http::HeaderMap;
use axum::routing::{MethodRouter, get, post};
use serde::Deserialize;
use serde_json::Value;

fn list_of(kind: Kind) -> MethodRouter<AppState> {
    get(
        move |State(s): State<AppState>, AuthUser(a): AuthUser, Path(id): Path<String>| async move {
            history::list(&s, &a, kind, &id).await.map(Json)
        },
    )
}

fn version_of(kind: Kind) -> MethodRouter<AppState> {
    get(
        move |State(s): State<AppState>,
              AuthUser(a): AuthUser,
              Path((id, n)): Path<(String, i64)>,
              Query(p): Query<Params>| async move {
            let compare_to = int(&p, "compare_to")?;
            history::get(&s, &a, kind, &id, n, compare_to)
                .await
                .map(Json)
        },
    )
}

fn restore_of(kind: Kind) -> MethodRouter<AppState> {
    post(
        move |State(s): State<AppState>,
              AuthUser(a): AuthUser,
              Path((id, n)): Path<(String, i64)>,
              headers: HeaderMap,
              body: Bytes| async move {
            let expected = history::parse_if_match(&headers)?;
            let reason = reason_of(&body)?;
            history::revert(&s, &a, kind, &id, n, expected, reason.as_deref())
                .await
                .map(Json)
        },
    )
}

pub fn routes() -> Router<AppState> {
    use Kind::*;
    Router::new()
        .route("/observations/{id}/versions", list_of(Observation))
        .route("/observations/{id}/versions/{n}", version_of(Observation))
        .route(
            "/observations/{id}/versions/{n}/restore",
            restore_of(Observation),
        )
        .route("/nests/{id}/versions", list_of(Nest))
        .route("/nests/{id}/versions/{n}", version_of(Nest))
        .route("/nests/{id}/versions/{n}/restore", restore_of(Nest))
        .route("/nest-visits/{id}/versions", list_of(Visit))
        .route("/nest-visits/{id}/versions/{n}", version_of(Visit))
        .route("/nest-visits/{id}/versions/{n}/restore", restore_of(Visit))
        .route("/nest-chicks/{id}/versions", list_of(Chick))
        .route("/nest-chicks/{id}/versions/{n}", version_of(Chick))
        .route("/nest-chicks/{id}/versions/{n}/restore", restore_of(Chick))
        .route("/field-days/{id}/versions", list_of(FieldDay))
        .route("/field-days/{id}/versions/{n}", version_of(FieldDay))
        .route(
            "/field-days/{id}/versions/{n}/restore",
            restore_of(FieldDay),
        )
        .route("/photos/{id}/versions", list_of(Photo))
        .route("/photos/{id}/versions/{n}", version_of(Photo))
        .route("/photos/{id}/versions/{n}/restore", restore_of(Photo))
        .route("/videos/{id}/versions", list_of(Video))
        .route("/videos/{id}/versions/{n}", version_of(Video))
        .route("/videos/{id}/versions/{n}/restore", restore_of(Video))
        .route("/admin/versions", get(feed))
        .route("/admin/versions/bulk-revert", post(bulk))
}

fn check_reason(reason: Option<String>) -> ApiResult<Option<String>> {
    let reason = reason
        .map(|r| r.trim().to_string())
        .filter(|r| !r.is_empty());
    if reason.as_ref().is_some_and(|r| r.chars().count() > 500) {
        return Err(ApiError::invalid("reason", "at most 500 characters"));
    }
    Ok(reason)
}

fn reason_of(body: &Bytes) -> ApiResult<Option<String>> {
    if body.iter().all(u8::is_ascii_whitespace) {
        return Ok(None);
    }
    let v: Value =
        serde_json::from_slice(body).map_err(|_| ApiError::invalid("body", "invalid JSON"))?;
    match v.get("reason") {
        None | Some(Value::Null) => Ok(None),
        Some(Value::String(s)) => check_reason(Some(s.clone())),
        Some(_) => Err(ApiError::invalid("reason", "must be a string")),
    }
}

fn day_bound(p: &Params, key: &str, upper: bool) -> ApiResult<Option<String>> {
    p.get(key)
        .map(|s| {
            paris_bound(s, upper)
                .ok_or_else(|| ApiError::invalid(key, "expected a date or an RFC 3339 timestamp"))
        })
        .transpose()
}

async fn feed(
    State(state): State<AppState>,
    AuthUser(actor): AuthUser,
    Query(p): Query<Params>,
) -> ApiResult<Json<Value>> {
    let kind = match p.get("entity_type") {
        None => None,
        Some(s) => {
            Some(Kind::parse(s).ok_or_else(|| ApiError::invalid("entity_type", "unknown type"))?)
        }
    };
    let filter = FeedFilter {
        actor_id: uuid_param(&p, "actor_id")?,
        kind,
        from: day_bound(&p, "from", false)?,
        to: day_bound(&p, "to", true)?,
        cursor: pair_cursor(&p)?,
        limit: limit(&p, 50, 200)?,
    };
    history::feed(&state, &actor, filter).await.map(Json)
}

#[derive(Deserialize)]
struct BulkBody {
    actor_id: String,
    since: String,
    until: Option<String>,
    #[serde(default)]
    dry_run: bool,
    expected_count: Option<usize>,
    reason: Option<String>,
}

async fn bulk(
    State(state): State<AppState>,
    AuthUser(actor): AuthUser,
    ApiJson(body): ApiJson<BulkBody>,
) -> ApiResult<Json<Value>> {
    if !valid_id(&body.actor_id) {
        return Err(ApiError::invalid("actor_id", "must be a lowercase UUID"));
    }
    let since = paris_bound(&body.since, false)
        .ok_or_else(|| ApiError::invalid("since", "expected a date or an RFC 3339 timestamp"))?;
    let until = match &body.until {
        None => None,
        Some(u) => Some(paris_bound(u, true).ok_or_else(|| {
            ApiError::invalid("until", "expected a date or an RFC 3339 timestamp")
        })?),
    };
    let req = BulkRequest {
        actor_id: body.actor_id,
        since,
        until,
        dry_run: body.dry_run,
        expected_count: body.expected_count,
        reason: check_reason(body.reason)?,
    };
    history::bulk_revert(&state, &actor, req).await.map(Json)
}
