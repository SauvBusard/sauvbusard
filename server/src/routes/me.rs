use crate::app::AppState;
use crate::auth::accounts::{
    confirm_identity, erase_user, event, other_active_admins, revoke_all_families, trash_content,
};
use crate::auth::extract::{ApiJson, GraceUser, MeUser};
use crate::auth::session::{FamilySpec, family_flags};
use crate::auth::{issue_pair, me_json, password, record_consent, valid_password, valid_pseudonym};
use crate::domain::reference::round3;
use crate::domain::time;
use crate::domain::{field_days, nests, observations, spec};
use crate::error::{ApiError, ApiResult, FieldError};
use axum::Json;
use axum::extract::State;
use axum::http::{HeaderValue, StatusCode, header};
use axum::response::{IntoResponse, Response};
use serde::Deserialize;
use serde_json::{Value, json};
use sqlx::Row;

pub async fn get(
    State(state): State<AppState>,
    GraceUser(actor): GraceUser,
) -> ApiResult<Json<Value>> {
    let mut conn = state.pool.acquire().await?;
    let now = state.clock.stamp();
    sqlx::query("UPDATE users SET last_seen_at = ? WHERE id = ?")
        .bind(&now)
        .bind(&actor.id)
        .execute(&mut *conn)
        .await?;
    Ok(Json(
        me_json(
            &mut conn,
            &actor.id,
            (
                &state.config.privacy_policy_version,
                &state.config.terms_version,
            ),
            actor.mfa,
        )
        .await?,
    ))
}

type Commune = (String, String, f64, f64);

fn home_commune(v: &Value) -> Result<Commune, Vec<FieldError>> {
    let mut errors = Vec::new();
    let insee = match v.get("insee").and_then(Value::as_str) {
        Some(s) if spec::valid_insee(s) => s.to_string(),
        _ => {
            errors.push(FieldError::new(
                "home_commune.insee",
                "must be a 5-character INSEE commune code",
            ));
            String::new()
        }
    };
    let name = match v.get("name").and_then(Value::as_str).map(str::trim) {
        Some(s) if (1..=80).contains(&s.chars().count()) => s.to_string(),
        _ => {
            errors.push(FieldError::new(
                "home_commune.name",
                "between 1 and 80 characters",
            ));
            String::new()
        }
    };
    let mut coord = |key: &str, min: f64, max: f64| match v.get(key).and_then(Value::as_f64) {
        Some(n) if n.is_finite() && (min..=max).contains(&n) => round3(n),
        _ => {
            errors.push(FieldError::new(
                format!("home_commune.{key}"),
                format!("must be between {min} and {max}"),
            ));
            0.0
        }
    };
    let lat = coord("lat", 41.0, 52.0);
    let lon = coord("lon", -6.0, 10.0);
    if errors.is_empty() {
        Ok((insee, name, lat, lon))
    } else {
        Err(errors)
    }
}

pub async fn patch(
    State(state): State<AppState>,
    MeUser(actor): MeUser,
    ApiJson(body): ApiJson<Value>,
) -> ApiResult<Json<Value>> {
    let mut errors = Vec::new();
    let pseudonym = match body.get("pseudonym") {
        None | Some(Value::Null) => None,
        Some(Value::String(s)) if valid_pseudonym(s) => Some(s.clone()),
        Some(_) => {
            errors.push(FieldError::new(
                "pseudonym",
                "3 to 32 characters among letters, digits, _ . -",
            ));
            None
        }
    };
    let display = match body.get("display_name") {
        None => None,
        Some(Value::Null) => Some(None),
        Some(Value::String(s)) if s.chars().count() <= 64 => {
            Some(Some(s.clone()).filter(|s| !s.trim().is_empty()))
        }
        Some(_) => {
            errors.push(FieldError::new("display_name", "at most 64 characters"));
            None
        }
    };
    let locale = match body.get("locale") {
        None | Some(Value::Null) => None,
        Some(Value::String(s)) if s == "fr" || s == "en" => Some(s.clone()),
        Some(_) => {
            errors.push(FieldError::new("locale", "must be fr or en"));
            None
        }
    };
    let commune = match body.get("home_commune") {
        None => None,
        Some(Value::Null) => Some(None),
        Some(v) => match home_commune(v) {
            Ok(c) => Some(Some(c)),
            Err(mut e) => {
                errors.append(&mut e);
                None
            }
        },
    };
    let mut identity_part = |field: &str| match body.get(field) {
        None => None,
        Some(Value::String(v)) => crate::auth::identity_value(&mut errors, field, Some(v.as_str())),
        Some(_) => crate::auth::identity_value(&mut errors, field, None),
    };
    let first_name = identity_part("first_name");
    let last_name = identity_part("last_name");
    let email = identity_part("email");
    let volunteer = match body.get("national_volunteer_id") {
        None => None,
        Some(v) => match crate::exports::national::volunteer_id(v) {
            Ok(id) => Some(id),
            Err(e) => {
                errors.push(e);
                None
            }
        },
    };
    if !errors.is_empty() {
        return Err(ApiError::validation(errors));
    }
    let mut tx = state.pool.begin_with("BEGIN IMMEDIATE").await?;
    if let Some(c) = &commune {
        let (insee, name, lat, lon) = match c {
            Some((i, n, la, lo)) => (Some(i), Some(n), Some(*la), Some(*lo)),
            None => (None, None, None, None),
        };
        sqlx::query(
            "UPDATE users SET home_commune_insee = ?, home_commune_name = ?, home_commune_lat = ?, home_commune_lon = ? WHERE id = ?",
        )
        .bind(insee)
        .bind(name)
        .bind(lat)
        .bind(lon)
        .bind(&actor.id)
        .execute(&mut *tx)
        .await?;
    }
    if let Some(v) = &volunteer {
        sqlx::query("UPDATE users SET national_volunteer_id = ? WHERE id = ?")
            .bind(v)
            .bind(&actor.id)
            .execute(&mut *tx)
            .await?;
    }
    if let Some(p) = &pseudonym {
        if crate::auth::accounts::pseudonym_taken(&mut tx, p, &actor.id).await? {
            return Err(ApiError::conflict("pseudonym_taken"));
        }
        sqlx::query("UPDATE users SET pseudonym = ? WHERE id = ?")
            .bind(p)
            .bind(&actor.id)
            .execute(&mut *tx)
            .await?;
    }
    if let Some(e) = &email {
        if crate::auth::accounts::email_taken(&mut tx, e, &actor.id).await? {
            return Err(ApiError::conflict("email_taken"));
        }
        sqlx::query("UPDATE users SET email = ? WHERE id = ?")
            .bind(e)
            .bind(&actor.id)
            .execute(&mut *tx)
            .await?;
    }
    for (col, v) in [("first_name", &first_name), ("last_name", &last_name)] {
        if let Some(v) = v {
            sqlx::query(sqlx::AssertSqlSafe(format!(
                "UPDATE users SET {col} = ? WHERE id = ?"
            )))
            .bind(v)
            .bind(&actor.id)
            .execute(&mut *tx)
            .await?;
        }
    }
    if let Some(d) = &display {
        sqlx::query("UPDATE users SET display_name = ? WHERE id = ?")
            .bind(d)
            .bind(&actor.id)
            .execute(&mut *tx)
            .await?;
    }
    if let Some(l) = &locale {
        sqlx::query("UPDATE users SET locale = ? WHERE id = ?")
            .bind(l)
            .bind(&actor.id)
            .execute(&mut *tx)
            .await?;
    }
    sqlx::query("UPDATE users SET updated_at = ? WHERE id = ?")
        .bind(time::now())
        .bind(&actor.id)
        .execute(&mut *tx)
        .await?;
    let me = me_json(
        &mut tx,
        &actor.id,
        (
            &state.config.privacy_policy_version,
            &state.config.terms_version,
        ),
        actor.mfa,
    )
    .await?;
    tx.commit().await?;
    Ok(Json(me))
}

#[derive(Deserialize)]
pub struct ResubmitReq {
    pseudonym: Option<String>,
    first_name: Option<String>,
    last_name: Option<String>,
    email: Option<String>,
    display_name: Option<String>,
    registration_note: Option<String>,
}

pub async fn resubmit(
    State(state): State<AppState>,
    MeUser(actor): MeUser,
    ApiJson(req): ApiJson<ResubmitReq>,
) -> ApiResult<Json<Value>> {
    let mut errors = Vec::new();
    if req
        .pseudonym
        .as_deref()
        .is_some_and(|p| !valid_pseudonym(p))
    {
        errors.push(FieldError::new(
            "pseudonym",
            "3 to 32 characters among letters, digits, _ . -",
        ));
    }
    if req
        .display_name
        .as_ref()
        .is_some_and(|d| d.chars().count() > 64)
    {
        errors.push(FieldError::new("display_name", "at most 64 characters"));
    }
    if req
        .registration_note
        .as_ref()
        .is_some_and(|d| d.chars().count() > 280)
    {
        errors.push(FieldError::new(
            "registration_note",
            "at most 280 characters",
        ));
    }
    let who = crate::auth::identity(
        &mut errors,
        req.first_name.as_deref(),
        req.last_name.as_deref(),
        req.email.as_deref(),
    );
    let Some(who) = who.filter(|_| errors.is_empty()) else {
        return Err(ApiError::validation(errors));
    };
    let at = state.clock.stamp();
    let mut tx = state.pool.begin_with("BEGIN IMMEDIATE").await?;
    let status: String = sqlx::query_scalar("SELECT status FROM users WHERE id = ?")
        .bind(&actor.id)
        .fetch_one(&mut *tx)
        .await?;
    if status != "rejected" {
        return Err(
            ApiError::code(StatusCode::UNPROCESSABLE_ENTITY, "invalid_transition")
                .detail("only a rejected account can resubmit its registration"),
        );
    }
    if let Some(p) = &req.pseudonym {
        if crate::auth::accounts::pseudonym_taken(&mut tx, p, &actor.id).await? {
            return Err(ApiError::conflict("pseudonym_taken"));
        }
        sqlx::query("UPDATE users SET pseudonym = ? WHERE id = ?")
            .bind(p)
            .bind(&actor.id)
            .execute(&mut *tx)
            .await?;
    }
    if crate::auth::accounts::email_taken(&mut tx, &who.email, &actor.id).await? {
        return Err(ApiError::conflict("email_taken"));
    }
    crate::auth::accounts::set_identity(&mut tx, &actor.id, &who).await?;
    sqlx::query(
        "UPDATE users SET status = 'pending', status_reason = NULL, status_changed_at = ?1, status_changed_by = ?2,
         display_name = ?3, registration_note = ?4, resubmitted_at = ?1, updated_at = ?1 WHERE id = ?2",
    )
    .bind(&at)
    .bind(&actor.id)
    .bind(req.display_name.filter(|d| !d.trim().is_empty()))
    .bind(req.registration_note.filter(|d| !d.trim().is_empty()))
    .execute(&mut *tx)
    .await?;
    event(&mut tx, &actor.id, "registration_resubmitted", None, &at).await?;
    let me = me_json(
        &mut tx,
        &actor.id,
        (
            &state.config.privacy_policy_version,
            &state.config.terms_version,
        ),
        actor.mfa,
    )
    .await?;
    tx.commit().await?;
    state
        .push
        .spawn_registration_pending(state.pool.clone(), state.clock.now());
    Ok(Json(me))
}

#[derive(Deserialize)]
pub struct DeleteReq {
    password: String,
    code: Option<String>,
    observations: String,
    #[serde(default)]
    immediate: bool,
}

pub async fn delete(
    State(state): State<AppState>,
    MeUser(actor): MeUser,
    ApiJson(req): ApiJson<DeleteReq>,
) -> ApiResult<Response> {
    if req.observations != "anonymise" && req.observations != "delete" {
        return Err(ApiError::invalid(
            "observations",
            "must be anonymise or delete",
        ));
    }
    super::security::throttle(&state, &actor.id)?;
    confirm_identity(&state, &actor.id, req.password, req.code.as_deref(), false).await?;
    let mut tx = state.pool.begin_with("BEGIN IMMEDIATE").await?;
    if actor.is_admin() && other_active_admins(&mut tx, &actor.id).await? == 0 {
        return Err(ApiError::invalid(
            "role",
            "at least one active administrator must remain",
        ));
    }
    if req.immediate {
        tx.commit().await?;
        erase_user(
            &state.pool,
            state.photos.as_ref(),
            &actor.id,
            &req.observations,
        )
        .await?;
        return Ok(StatusCode::NO_CONTENT.into_response());
    }
    let now = state.clock.now();
    let at = time::fmt(now);
    let due = time::fmt(
        now + chrono::Duration::days(i64::from(state.config.account_deletion_grace_days.min(28))),
    );
    sqlx::query(
        "UPDATE users SET deletion_requested_at = ?, deletion_due_at = ?, deletion_mode = ?, updated_at = ? WHERE id = ?",
    )
    .bind(&at)
    .bind(&due)
    .bind(&req.observations)
    .bind(&at)
    .bind(&actor.id)
    .execute(&mut *tx)
    .await?;
    revoke_all_families(&mut tx, &actor.id, &at).await?;
    if req.observations == "delete" {
        crate::history::begin_as(&mut tx, &actor, &at).await?;
        trash_content(&mut tx, &actor.id, &at).await?;
    }
    event(&mut tx, &actor.id, "deletion_requested", None, &at).await?;
    crate::history::commit(tx).await?;
    Ok((
        StatusCode::ACCEPTED,
        Json(json!({ "deletion_due_at": due, "mode": req.observations })),
    )
        .into_response())
}

#[derive(Deserialize)]
pub struct PasswordReq {
    current_password: String,
    new_password: String,
}

pub async fn change_password(
    State(state): State<AppState>,
    MeUser(actor): MeUser,
    headers: axum::http::HeaderMap,
    ApiJson(req): ApiJson<PasswordReq>,
) -> ApiResult<Response> {
    super::security::throttle(&state, &actor.id)?;
    crate::auth::accounts::check_password(&state, &actor.id, req.current_password).await?;
    if !valid_password(&req.new_password) {
        return Err(ApiError::invalid("new_password", "10 to 128 characters"));
    }
    let new_hash = password::hash(req.new_password)
        .await
        .map_err(ApiError::internal)?;
    let at = state.clock.stamp();
    let mut tx = state.pool.begin_with("BEGIN IMMEDIATE").await?;
    let flags = if actor.sid.is_empty() {
        None
    } else {
        family_flags(&mut tx, &actor.sid).await?
    };
    sqlx::query(
        "UPDATE users SET password_hash = ?, password_changed_at = ?, updated_at = ? WHERE id = ?",
    )
    .bind(new_hash)
    .bind(&at)
    .bind(&at)
    .bind(&actor.id)
    .execute(&mut *tx)
    .await?;
    revoke_all_families(&mut tx, &actor.id, &at).await?;
    event(&mut tx, &actor.id, "password_changed", None, &at).await?;
    let mut spec = FamilySpec::new(&state, actor.mfa, false, false).device(&headers);
    if let Some((_, web, expires)) = flags
        && web
    {
        spec.web = true;
        spec.expires_at = expires;
    }
    let out = issue_pair(&state, &mut tx, &actor.id, actor.role.as_str(), &spec).await?;
    tx.commit().await?;
    Ok(out.respond(StatusCode::OK))
}

pub async fn list_consents(
    State(state): State<AppState>,
    MeUser(actor): MeUser,
) -> ApiResult<Json<Value>> {
    let rows = sqlx::query("SELECT privacy_policy_version, accepted_at FROM consents WHERE user_id = ? ORDER BY accepted_at DESC, rowid DESC")
        .bind(&actor.id)
        .fetch_all(&state.pool)
        .await?;
    Ok(Json(Value::Array(rows.iter().map(consent_json).collect())))
}

fn consent_json(r: &sqlx::sqlite::SqliteRow) -> Value {
    json!({
        "privacy_policy_version": r.get::<String, _>("privacy_policy_version"),
        "accepted_at": r.get::<String, _>("accepted_at"),
    })
}

#[derive(Deserialize)]
pub struct ConsentReq {
    privacy_policy_version: String,
}

pub async fn give_consent(
    State(state): State<AppState>,
    MeUser(actor): MeUser,
    ApiJson(req): ApiJson<ConsentReq>,
) -> ApiResult<Response> {
    if req.privacy_policy_version != state.config.privacy_policy_version {
        return Err(
            ApiError::code(StatusCode::UNPROCESSABLE_ENTITY, "consent_version_mismatch").detail(
                format!("current version is {}", state.config.privacy_policy_version),
            ),
        );
    }
    let mut tx = state.pool.begin_with("BEGIN IMMEDIATE").await?;
    record_consent(&mut tx, &actor.id, &req.privacy_policy_version).await?;
    let row = sqlx::query("SELECT privacy_policy_version, accepted_at FROM consents WHERE user_id = ? AND privacy_policy_version = ?")
        .bind(&actor.id)
        .bind(&req.privacy_policy_version)
        .fetch_one(&mut *tx)
        .await?;
    tx.commit().await?;
    Ok((StatusCode::CREATED, Json(consent_json(&row))).into_response())
}

pub async fn export(State(state): State<AppState>, MeUser(actor): MeUser) -> ApiResult<Response> {
    let mut conn = state.pool.acquire().await?;
    let rows = sqlx::query(sqlx::AssertSqlSafe(format!(
        "{} WHERE o.author_id = ? ORDER BY o.created_at, o.id",
        observations::SELECT
    )))
    .bind(&actor.id)
    .fetch_all(&mut *conn)
    .await?;
    let obs = observations::view_rows(&mut conn, &rows, &actor, false, &state.signer).await?;
    let rows = sqlx::query(sqlx::AssertSqlSafe(format!(
        "{} WHERE n.author_id = ? ORDER BY n.created_at, n.id",
        nests::SELECT
    )))
    .bind(&actor.id)
    .fetch_all(&mut *conn)
    .await?;
    let nest_list = nests::view_rows(&mut conn, &rows, &actor, &state.signer).await?;
    let visits: Vec<Value> =
        sqlx::query("SELECT * FROM nest_visits WHERE author_id = ? ORDER BY created_at, id")
            .bind(&actor.id)
            .fetch_all(&mut *conn)
            .await?
            .iter()
            .map(nests::visit_json)
            .collect();
    let chicks: Vec<Value> =
        sqlx::query("SELECT * FROM nest_chicks WHERE author_id = ? ORDER BY created_at, id")
            .bind(&actor.id)
            .fetch_all(&mut *conn)
            .await?
            .iter()
            .map(nests::chick_json)
            .collect();
    let day_rows = sqlx::query(sqlx::AssertSqlSafe(format!(
        "{} WHERE f.author_id = ? ORDER BY f.created_at, f.id",
        field_days::SELECT
    )))
    .bind(&actor.id)
    .fetch_all(&mut *conn)
    .await?;
    let field_day_list: Vec<Value> = day_rows.iter().map(field_days::view_json).collect();
    let votes: Vec<Value> = sqlx::query("SELECT observation_id, value, updated_at FROM votes WHERE voter_id = ? ORDER BY created_at")
        .bind(&actor.id)
        .fetch_all(&mut *conn)
        .await?
        .iter()
        .map(|r| json!({"observation_id": r.get::<String, _>("observation_id"), "value": r.get::<i64, _>("value"), "updated_at": r.get::<String, _>("updated_at")}))
        .collect();
    let given: Vec<Value> = sqlx::query("SELECT user_id, created_at FROM endorsements WHERE endorser_id = ? ORDER BY created_at")
        .bind(&actor.id)
        .fetch_all(&mut *conn)
        .await?
        .iter()
        .map(|r| json!({"user_id": r.get::<String, _>("user_id"), "created_at": r.get::<String, _>("created_at")}))
        .collect();
    let received: i64 = sqlx::query_scalar("SELECT COUNT(*) FROM endorsements WHERE user_id = ?")
        .bind(&actor.id)
        .fetch_one(&mut *conn)
        .await?;
    let consents: Vec<Value> = sqlx::query("SELECT privacy_policy_version, accepted_at FROM consents WHERE user_id = ? ORDER BY accepted_at DESC, rowid DESC")
        .bind(&actor.id)
        .fetch_all(&mut *conn)
        .await?
        .iter()
        .map(consent_json)
        .collect();
    let reports: Vec<Value> =
        sqlx::query("SELECT * FROM reports WHERE reporter_id = ? ORDER BY created_at, id")
            .bind(&actor.id)
            .fetch_all(&mut *conn)
            .await?
            .iter()
            .map(crate::routes::reports::report_json)
            .collect();
    let blocks: Vec<Value> = sqlx::query(
        "SELECT blocked_id, created_at FROM user_blocks WHERE blocker_id = ? ORDER BY created_at",
    )
    .bind(&actor.id)
    .fetch_all(&mut *conn)
    .await?
    .iter()
    .map(|r| json!({"user_id": r.get::<String, _>("blocked_id"), "created_at": r.get::<String, _>("created_at")}))
    .collect();
    let terms: Vec<Value> = sqlx::query(
        "SELECT terms_version, accepted_at FROM terms_acceptances WHERE user_id = ? ORDER BY accepted_at",
    )
    .bind(&actor.id)
    .fetch_all(&mut *conn)
    .await?
    .iter()
    .map(|r| json!({"terms_version": r.get::<String, _>("terms_version"), "accepted_at": r.get::<String, _>("accepted_at")}))
    .collect();
    let views: Vec<Value> =
        sqlx::query("SELECT * FROM saved_views WHERE user_id = ? ORDER BY created_at, id")
            .bind(&actor.id)
            .fetch_all(&mut *conn)
            .await?
            .iter()
            .map(crate::routes::views::view_json)
            .collect();
    let changes: Vec<Value> = sqlx::query(
        "SELECT entity_type, entity_id, version, kind, via, reason, created_at FROM content_versions WHERE actor_id = ? ORDER BY created_at, id",
    )
    .bind(&actor.id)
    .fetch_all(&mut *conn)
    .await?
    .iter()
    .map(|r| {
        json!({
            "entity_type": r.get::<String, _>("entity_type"),
            "entity_id": r.get::<String, _>("entity_id"),
            "version": r.get::<i64, _>("version"),
            "kind": r.get::<String, _>("kind"),
            "via": r.get::<String, _>("via"),
            "reason": r.get::<Option<String>, _>("reason"),
            "created_at": r.get::<String, _>("created_at"),
        })
    })
    .collect();
    let preferences: serde_json::Map<String, Value> = sqlx::query(
        "SELECT kind, enabled FROM notification_preferences WHERE account_id = ? ORDER BY kind",
    )
    .bind(&actor.id)
    .fetch_all(&mut *conn)
    .await?
    .iter()
    .map(|r| {
        (
            r.get::<String, _>("kind"),
            json!(r.get::<i64, _>("enabled") == 1),
        )
    })
    .collect();
    let devices: Vec<Value> = sqlx::query(
        "SELECT id, platform, created_at, last_used_at FROM push_devices WHERE account_id = ? ORDER BY created_at DESC, id DESC",
    )
    .bind(&actor.id)
    .fetch_all(&mut *conn)
    .await?
    .iter()
    .map(|r| {
        json!({
            "id": r.get::<String, _>("id"),
            "platform": r.get::<String, _>("platform"),
            "created_at": r.get::<String, _>("created_at"),
            "last_used_at": r.get::<String, _>("last_used_at"),
        })
    })
    .collect();
    let authored: Vec<Value> = sqlx::query(
        "SELECT id, title, body, audience, grades, created_at FROM admin_notifications WHERE author_id = ? ORDER BY created_at, id",
    )
    .bind(&actor.id)
    .fetch_all(&mut *conn)
    .await?
    .iter()
    .map(|r| {
        json!({
            "id": r.get::<String, _>("id"),
            "title": r.get::<String, _>("title"),
            "body": r.get::<String, _>("body"),
            "audience": r.get::<String, _>("audience"),
            "grades": serde_json::from_str::<Value>(&r.get::<String, _>("grades")).unwrap_or_else(|_| json!([])),
            "created_at": r.get::<String, _>("created_at"),
        })
    })
    .collect();
    let user = me_json(
        &mut conn,
        &actor.id,
        (
            &state.config.privacy_policy_version,
            &state.config.terms_version,
        ),
        actor.mfa,
    )
    .await?;
    let card_stored: bool =
        sqlx::query_scalar("SELECT membership_card_key IS NOT NULL FROM users WHERE id = ?")
            .bind(&actor.id)
            .fetch_one(&mut *conn)
            .await?;
    let body = json!({
        "generated_at": time::now(),
        "user": user,
        "membership_card_url": card_stored.then_some("/api/v1/me/membership-card"),
        "consents": consents,
        "terms_acceptances": terms,
        "reports": reports,
        "blocks": blocks,
        "saved_views": views,
        "observations": obs,
        "nests": nest_list,
        "nest_visits": visits,
        "nest_chicks": chicks,
        "field_days": field_day_list,
        "votes": votes,
        "endorsements_given": given,
        "endorsements_received_count": received,
        "content_changes": changes,
        "notification_preferences": preferences,
        "push_devices": devices,
        "admin_notifications_authored": authored,
    });
    let mut res = Json(body).into_response();
    res.headers_mut().insert(
        header::CONTENT_DISPOSITION,
        HeaderValue::from_static("attachment; filename=\"sauvbusard-export.json\""),
    );
    Ok(res)
}
