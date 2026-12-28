pub mod accounts;
pub mod client_ip;
pub mod crypto;
pub mod extract;
pub mod limiter;
pub mod mfa;
pub mod password;
pub mod pat;
pub mod session;
pub mod token;

pub use session::{issue_pair, logout, refresh};

use crate::app::AppState;
use crate::domain::actor::Role;
use crate::domain::time;
use crate::error::{ApiError, ApiResult, FieldError};
use accounts::{
    FactorMode, NewUser, check_second_factor, email_taken, event, insert_user, new_recovery_codes,
    pseudonym_taken, recover_lock_state, retry_in, revoke_all_families, session_blocked,
    set_identity,
};
use axum::Json;
use axum::extract::State;
use axum::http::{HeaderMap, StatusCode};
use axum::response::{IntoResponse, Response};
use extract::{ApiJson, ClientIp};
use serde::Deserialize;
use serde_json::{Value, json};
use session::{FamilySpec, check_web_request};
use sqlx::{Row, SqliteConnection};
use std::time::Duration;

pub fn valid_pseudonym(s: &str) -> bool {
    let n = s.chars().count();
    (3..=PSEUDONYM_MAX).contains(&n)
        && s.chars()
            .all(|c| c.is_ascii_alphanumeric() || matches!(c, '_' | '.' | '-'))
}

pub fn valid_password(s: &str) -> bool {
    (10..=128).contains(&s.chars().count())
}

pub const PSEUDONYM_MAX: usize = 32;
pub const NAME_MAX: usize = 64;
pub const EMAIL_MAX: usize = 254;

pub fn valid_email(s: &str) -> bool {
    if !(3..=EMAIL_MAX).contains(&s.chars().count())
        || s.chars().any(|c| c.is_whitespace() || c.is_control())
    {
        return false;
    }
    let Some((local, domain)) = s.split_once('@') else {
        return false;
    };
    !local.is_empty()
        && !domain.contains('@')
        && domain.contains('.')
        && !domain.starts_with('.')
        && !domain.ends_with('.')
        && !domain.contains("..")
}

pub struct Identity {
    pub first_name: String,
    pub last_name: String,
    pub email: String,
}

pub fn identity_value(
    errors: &mut Vec<FieldError>,
    field: &str,
    value: Option<&str>,
) -> Option<String> {
    let v = value.map(str::trim).unwrap_or_default();
    let ok = if field == "email" {
        valid_email(v)
    } else {
        (1..=NAME_MAX).contains(&v.chars().count()) && !v.chars().any(char::is_control)
    };
    if ok {
        return Some(v.to_string());
    }
    errors.push(FieldError::new(
        field,
        if field == "email" {
            "a valid email address of at most 254 characters is required"
        } else {
            "1 to 64 characters required"
        },
    ));
    None
}

pub fn identity(
    errors: &mut Vec<FieldError>,
    first_name: Option<&str>,
    last_name: Option<&str>,
    email: Option<&str>,
) -> Option<Identity> {
    let first_name = identity_value(errors, "first_name", first_name);
    let last_name = identity_value(errors, "last_name", last_name);
    let email = identity_value(errors, "email", email);
    Some(Identity {
        first_name: first_name?,
        last_name: last_name?,
        email: email?,
    })
}

pub async fn me_json(
    conn: &mut SqliteConnection,
    id: &str,
    versions: (&str, &str),
    mfa_session: bool,
) -> Result<Value, sqlx::Error> {
    let (current_version, terms_version) = versions;
    let u = sqlx::query(
        "SELECT id, pseudonym, display_name, first_name, last_name, email, role, status, status_reason, locale, created_at,
                totp_enabled_at IS NOT NULL AS totp_enabled, deletion_due_at,
                membership_card_state, membership_card_submitted_at, membership_card_resubmit_reason,
                membership_card_requested_at, membership_card_verified_at,
                staff, home_commune_insee, home_commune_name, home_commune_lat, home_commune_lon, national_volunteer_id
         FROM users WHERE id = ?",
    )
    .bind(id)
    .fetch_one(&mut *conn)
    .await?;
    let role: String = u.get("role");
    let totp_enabled = u.get::<i64, _>("totp_enabled") == 1;
    let sectors: Vec<String> = if Role::parse(&role).can_hold_sectors() {
        sqlx::query_scalar(
            "SELECT sector_id FROM sector_coordinators WHERE user_id = ? ORDER BY sector_id",
        )
        .bind(id)
        .fetch_all(&mut *conn)
        .await?
    } else {
        Vec::new()
    };
    let latest: Option<String> = sqlx::query_scalar(
        "SELECT privacy_policy_version FROM consents WHERE user_id = ? ORDER BY accepted_at DESC, rowid DESC LIMIT 1",
    )
    .bind(id)
    .fetch_optional(&mut *conn)
    .await?;
    let accepted_current: i64 = sqlx::query_scalar(
        "SELECT COUNT(*) FROM consents WHERE user_id = ? AND privacy_policy_version = ?",
    )
    .bind(id)
    .bind(current_version)
    .fetch_one(&mut *conn)
    .await?;
    let remaining = sqlx::query_scalar!(
        r#"SELECT COUNT(*) AS "n!: i64" FROM recovery_codes WHERE user_id = ? AND used_at IS NULL"#,
        id
    )
    .fetch_one(&mut *conn)
    .await?;
    let pending_approvals: Option<i64> = if role == "admin" {
        Some(
            sqlx::query_scalar("SELECT COUNT(*) FROM users WHERE status = 'pending'")
                .fetch_one(&mut *conn)
                .await?,
        )
    } else {
        None
    };
    let open_reports: Option<i64> = if role == "admin" {
        Some(crate::moderation::open_report_targets(&mut *conn).await?)
    } else {
        None
    };
    let accepted_terms: Option<String> = sqlx::query_scalar(
        "SELECT terms_version FROM terms_acceptances WHERE user_id = ? ORDER BY accepted_at DESC, terms_version DESC LIMIT 1",
    )
    .bind(id)
    .fetch_optional(&mut *conn)
    .await?;
    let terms_current =
        crate::moderation::guard::terms_accepted(&mut *conn, id, terms_version).await?;
    let video_bytes: i64 = sqlx::query_scalar(
        "SELECT COALESCE(SUM(bytes + poster_bytes), 0) FROM videos WHERE author_id = ?",
    )
    .bind(id)
    .fetch_one(&mut *conn)
    .await?;
    let photo_bytes: i64 =
        sqlx::query_scalar("SELECT COALESCE(SUM(bytes), 0) FROM photos WHERE author_id = ?")
            .bind(id)
            .fetch_one(&mut *conn)
            .await?;
    Ok(json!({
        "id": u.get::<String, _>("id"),
        "pseudonym": u.get::<String, _>("pseudonym"),
        "display_name": u.get::<Option<String>, _>("display_name"),
        "first_name": u.get::<Option<String>, _>("first_name"),
        "last_name": u.get::<Option<String>, _>("last_name"),
        "email": u.get::<Option<String>, _>("email"),
        "role": role,
        "status": u.get::<String, _>("status"),
        "status_reason": u.get::<Option<String>, _>("status_reason"),
        "locale": u.get::<String, _>("locale"),
        "created_at": u.get::<String, _>("created_at"),
        "coordinator_sector_ids": sectors,
        "accepted_privacy_policy_version": latest,
        "consent_required": accepted_current == 0,
        "totp_enabled": totp_enabled,
        "mfa_session": mfa_session && totp_enabled,
        "recovery_codes_remaining": remaining,
        "deletion_due_at": u.get::<Option<String>, _>("deletion_due_at"),
        "pending_approvals": pending_approvals,
        "open_reports": open_reports,
        "accepted_terms_version": accepted_terms,
        "terms_required": !terms_current,
        "video_bytes_used": video_bytes,
        "photo_bytes_used": photo_bytes,
        "membership_card": crate::routes::membership_card::card_json(&u),
        "staff": u.get::<i64, _>("staff") != 0,
        "home_commune": u.get::<Option<String>, _>("home_commune_insee").map(|insee| json!({
            "insee": insee,
            "name": u.get::<Option<String>, _>("home_commune_name"),
            "lat": u.get::<Option<f64>, _>("home_commune_lat"),
            "lon": u.get::<Option<f64>, _>("home_commune_lon"),
        })),
        "national_volunteer_id": u.get::<Option<String>, _>("national_volunteer_id"),
    }))
}

pub fn web_grade(role: Role) -> ApiResult<()> {
    if role < Role::ConfirmedObserver {
        Err(ApiError::grade_insufficient(Role::ConfirmedObserver))
    } else {
        Ok(())
    }
}

pub fn check_web_grade(kind: SessionKind, role: &str, status: &str) -> ApiResult<()> {
    if kind == SessionKind::Web && status == "active" {
        web_grade(Role::parse(role))
    } else {
        Ok(())
    }
}

fn throttle(state: &AppState, ip: &str, scope: &str) -> ApiResult<()> {
    state
        .limiter
        .check(
            &format!("{scope}:{ip}"),
            state.config.auth_rate_limit_per_min,
            Duration::from_secs(60),
        )
        .map_err(ApiError::rate_limited)
}

#[derive(Deserialize)]
pub struct RegisterReq {
    pseudonym: String,
    password: String,
    display_name: Option<String>,
    first_name: Option<String>,
    last_name: Option<String>,
    email: Option<String>,
    registration_note: Option<String>,
    accepted_privacy_policy_version: String,
    accepted_terms_version: String,
    #[serde(default)]
    session: SessionKind,
    #[serde(default)]
    remember: bool,
}

pub async fn register(
    State(state): State<AppState>,
    ClientIp(ip): ClientIp,
    headers: HeaderMap,
    ApiJson(req): ApiJson<RegisterReq>,
) -> ApiResult<Response> {
    throttle(&state, &ip, "auth")?;
    let web = req.session == SessionKind::Web;
    if web {
        check_web_request(&state, &headers)?;
    }
    if !state.config.registration_open {
        return Err(ApiError::code(
            StatusCode::SERVICE_UNAVAILABLE,
            "registration_closed",
        ));
    }
    let mut errors = Vec::new();
    if !valid_pseudonym(&req.pseudonym) {
        errors.push(FieldError::new(
            "pseudonym",
            "3 to 32 characters among letters, digits, _ . -",
        ));
    }
    if !valid_password(&req.password) {
        errors.push(FieldError::new("password", "10 to 128 characters"));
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
    let who = identity(
        &mut errors,
        req.first_name.as_deref(),
        req.last_name.as_deref(),
        req.email.as_deref(),
    );
    let Some(who) = who.filter(|_| errors.is_empty()) else {
        return Err(ApiError::validation(errors));
    };
    if req.accepted_privacy_policy_version != state.config.privacy_policy_version {
        return Err(
            ApiError::code(StatusCode::UNPROCESSABLE_ENTITY, "consent_version_mismatch").detail(
                format!("current version is {}", state.config.privacy_policy_version),
            ),
        );
    }
    if req.accepted_terms_version != state.config.terms_version {
        return Err(
            ApiError::code(StatusCode::UNPROCESSABLE_ENTITY, "consent_version_mismatch")
                .detail(format!("current version is {}", state.config.terms_version)),
        );
    }
    state.keys()?;
    let hash = password::hash(req.password.clone())
        .await
        .map_err(ApiError::internal)?;
    let id = uuid::Uuid::now_v7().to_string();
    let now = state.clock.stamp();
    let display_name = req.display_name.filter(|d| !d.trim().is_empty());
    let note = req.registration_note.filter(|d| !d.trim().is_empty());
    let mut tx = state.pool.begin_with("BEGIN IMMEDIATE").await?;
    if pseudonym_taken(&mut tx, &req.pseudonym, "").await? {
        return Err(ApiError::conflict("pseudonym_taken"));
    }
    if email_taken(&mut tx, &who.email, "").await? {
        return Err(ApiError::conflict("email_taken"));
    }
    insert_user(
        &mut tx,
        &NewUser {
            id: &id,
            pseudonym: &req.pseudonym,
            display_name: display_name.as_deref(),
            password_hash: &hash,
            role: "observer",
            status: "pending",
            registration_note: note.as_deref(),
            membership_card_state: if state.config.registration_requires_membership_card {
                "missing"
            } else {
                "not_required"
            },
            created_at: &now,
        },
    )
    .await?;
    set_identity(&mut tx, &id, &who).await?;
    record_consent(&mut tx, &id, &state.config.privacy_policy_version).await?;
    crate::routes::reports::record_terms(&mut tx, &id, &state.config.terms_version, &now).await?;
    event(&mut tx, &id, "registered", None, &now).await?;
    let codes = new_recovery_codes(&state, &mut tx, &id, &now).await?;
    let spec = FamilySpec::new(&state, false, web, web && req.remember).device(&headers);
    let out = issue_pair(&state, &mut tx, &id, "observer", &spec).await?;
    tx.commit().await?;
    state
        .push
        .spawn_registration_pending(state.pool.clone(), state.clock.now());
    Ok(out
        .with("recovery_codes", json!(codes))
        .respond(StatusCode::CREATED))
}

pub async fn record_consent(
    conn: &mut SqliteConnection,
    user_id: &str,
    version: &str,
) -> Result<(), sqlx::Error> {
    let id = uuid::Uuid::now_v7().to_string();
    let now = time::now();
    sqlx::query(
        "INSERT OR IGNORE INTO consents (id, user_id, privacy_policy_version, accepted_at) VALUES (?, ?, ?, ?)",
    )
    .bind(id)
    .bind(user_id)
    .bind(version)
    .bind(now)
    .execute(conn)
    .await?;
    Ok(())
}

#[derive(Deserialize, Clone, Copy, PartialEq, Eq, Default)]
#[serde(rename_all = "lowercase")]
pub enum SessionKind {
    #[default]
    App,
    Web,
}

#[derive(Deserialize)]
pub struct LoginReq {
    login: String,
    password: String,
    #[serde(default)]
    session: SessionKind,
    #[serde(default)]
    remember: bool,
}

async fn finish_login(
    state: &AppState,
    conn: &mut SqliteConnection,
    user_id: &str,
    role: &str,
    (kind, remember): (SessionKind, bool),
    device: Option<String>,
    mfa_enabled: bool,
) -> ApiResult<Response> {
    let web = kind == SessionKind::Web;
    let remember = web && remember;
    if mfa_enabled {
        let token = state
            .challenges
            .create(user_id, web, remember, state.clock.now());
        return Ok(Json(json!({
            "mfa_required": true,
            "mfa_token": token,
            "expires_in": mfa::CHALLENGE_TTL_S,
        }))
        .into_response());
    }
    let mut spec = FamilySpec::new(state, false, web, remember);
    spec.device = device;
    Ok(issue_pair(state, conn, user_id, role, &spec)
        .await?
        .respond(StatusCode::OK))
}

const LOGIN_FAILURES: u32 = 20;
const LOGIN_FAILURE_WINDOW: std::time::Duration = std::time::Duration::from_secs(15 * 60);

pub async fn login(
    State(state): State<AppState>,
    ClientIp(ip): ClientIp,
    headers: HeaderMap,
    ApiJson(req): ApiJson<LoginReq>,
) -> ApiResult<Response> {
    throttle(&state, &ip, "auth")?;
    if req.session == SessionKind::Web {
        check_web_request(&state, &headers)?;
    }
    let login = req.login.trim();
    if login.chars().count() > PSEUDONYM_MAX {
        let _ = password::hash(req.password).await;
        return Err(ApiError::unauthorized("invalid_credentials"));
    }
    let account_key = format!("login-fail:{}", login.to_lowercase());
    if let Some(wait) = state
        .limiter
        .blocked(&account_key, LOGIN_FAILURES, LOGIN_FAILURE_WINDOW)
    {
        return Err(ApiError::rate_limited(wait));
    }
    let user = sqlx::query!(
        r#"SELECT id AS "id!", password_hash, role, status, totp_enabled_at IS NOT NULL AS "totp!: i64" FROM users WHERE pseudonym = ?"#,
        login
    )
    .fetch_optional(&state.pool)
    .await?;
    let Some(user) = user else {
        let _ = password::hash(req.password).await;
        let _ = state
            .limiter
            .check(&account_key, LOGIN_FAILURES, LOGIN_FAILURE_WINDOW);
        return Err(ApiError::unauthorized("invalid_credentials"));
    };
    if !password::verify(req.password, user.password_hash.clone()).await {
        let _ = state
            .limiter
            .check(&account_key, LOGIN_FAILURES, LOGIN_FAILURE_WINDOW);
        return Err(ApiError::unauthorized("invalid_credentials"));
    }
    if let Some(err) = session_blocked(&user.status) {
        return Err(err);
    }
    check_web_grade(req.session, &user.role, &user.status)?;
    let id = user.id.clone();
    let locked: Option<String> =
        sqlx::query_scalar("SELECT mfa_locked_until FROM users WHERE id = ?")
            .bind(&id)
            .fetch_one(&state.pool)
            .await?;
    if user.totp == 1
        && let Some(wait) = locked.and_then(|u| retry_in(&u, state.clock.now()))
    {
        return Err(ApiError::locked("mfa_locked", wait));
    }
    let mut tx = state.pool.begin_with("BEGIN IMMEDIATE").await?;
    sqlx::query("UPDATE users SET last_seen_at = ? WHERE id = ?")
        .bind(state.clock.stamp())
        .bind(&id)
        .execute(&mut *tx)
        .await?;
    let out = finish_login(
        &state,
        &mut tx,
        &id,
        &user.role,
        (req.session, req.remember),
        session::device_label(&headers),
        user.totp == 1,
    )
    .await?;
    tx.commit().await?;
    Ok(out)
}

#[derive(Deserialize)]
pub struct MfaReq {
    mfa_token: String,
    code: String,
}

pub async fn login_mfa(
    State(state): State<AppState>,
    ClientIp(ip): ClientIp,
    headers: HeaderMap,
    ApiJson(req): ApiJson<MfaReq>,
) -> ApiResult<Response> {
    throttle(&state, &ip, "auth")?;
    let Some((user_id, web, remember)) = state.challenges.peek(&req.mfa_token, state.clock.now())
    else {
        return Err(ApiError::unauthorized("mfa_invalid"));
    };
    let mut tx = state.pool.begin_with("BEGIN IMMEDIATE").await?;
    let user = sqlx::query(
        "SELECT role, status, totp_enabled_at IS NOT NULL AS totp FROM users WHERE id = ?",
    )
    .bind(&user_id)
    .fetch_optional(&mut *tx)
    .await?;
    let Some(user) = user else {
        state.challenges.finish(&req.mfa_token);
        return Err(ApiError::unauthorized("mfa_invalid"));
    };
    if let Some(err) = session_blocked(&user.get::<String, _>("status")) {
        state.challenges.finish(&req.mfa_token);
        return Err(err);
    }
    if let Err(err) = check_web_grade(
        if web {
            SessionKind::Web
        } else {
            SessionKind::App
        },
        &user.get::<String, _>("role"),
        &user.get::<String, _>("status"),
    ) {
        state.challenges.finish(&req.mfa_token);
        return Err(err);
    }
    if user.get::<i64, _>("totp") != 1 {
        state.challenges.finish(&req.mfa_token);
        return Err(ApiError::unauthorized("mfa_invalid"));
    }
    let ok = check_second_factor(&state, &mut tx, &user_id, &req.code, FactorMode::Login).await?;
    if !ok {
        tx.commit().await?;
        state.challenges.fail(&req.mfa_token);
        return Err(ApiError::unauthorized("mfa_invalid"));
    }
    state.challenges.finish(&req.mfa_token);
    let spec = FamilySpec::new(&state, true, web, remember).device(&headers);
    let out = issue_pair(
        &state,
        &mut tx,
        &user_id,
        &user.get::<String, _>("role"),
        &spec,
    )
    .await?;
    tx.commit().await?;
    Ok(out.respond(StatusCode::OK))
}

#[derive(Deserialize)]
pub struct RecoverReq {
    login: String,
    code: String,
    new_password: String,
    #[serde(default)]
    session: SessionKind,
    #[serde(default)]
    remember: bool,
}

pub async fn recover(
    State(state): State<AppState>,
    ClientIp(ip): ClientIp,
    headers: HeaderMap,
    ApiJson(req): ApiJson<RecoverReq>,
) -> ApiResult<Response> {
    state
        .limiter
        .check(&format!("recover:{ip}"), 10, Duration::from_secs(15 * 60))
        .map_err(ApiError::rate_limited)?;
    if req.session == SessionKind::Web {
        check_web_request(&state, &headers)?;
    }
    if !valid_password(&req.new_password) {
        return Err(ApiError::invalid("new_password", "10 to 128 characters"));
    }
    let keys = state.keys()?;
    let normalized = crypto::normalize_code(&req.code);
    let kind = match normalized.len() {
        12 => "recovery",
        10 => "reset",
        _ => "none",
    };
    let now = state.clock.now();
    let at = time::fmt(now);
    let mut tx = state.pool.begin_with("BEGIN IMMEDIATE").await?;
    let user = sqlx::query(
        "SELECT id, role, status, recover_locked_until, totp_enabled_at IS NOT NULL AS totp FROM users WHERE pseudonym = ?",
    )
    .bind(req.login.trim())
    .fetch_optional(&mut *tx)
    .await?;
    let Some(user) = user else {
        let _ = keys.hash_code("recovery", &normalized);
        return Err(ApiError::unauthorized("recovery_invalid"));
    };
    let user_id: String = user.get("id");
    if let Some(wait) = user
        .get::<Option<String>, _>("recover_locked_until")
        .and_then(|u| retry_in(&u, now))
    {
        return Err(ApiError::locked("recovery_locked", wait));
    }
    let mut valid = false;
    let mut issuer: Option<String> = None;
    if kind == "recovery" {
        let rows = sqlx::query(
            "SELECT code_hash FROM recovery_codes WHERE user_id = ? AND used_at IS NULL",
        )
        .bind(&user_id)
        .fetch_all(&mut *tx)
        .await?;
        for r in &rows {
            if keys.code_matches("recovery", &normalized, &r.get::<String, _>("code_hash")) {
                valid = true;
                sqlx::query(
                    "UPDATE recovery_codes SET used_at = ? WHERE user_id = ? AND code_hash = ?",
                )
                .bind(&at)
                .bind(&user_id)
                .bind(r.get::<String, _>("code_hash"))
                .execute(&mut *tx)
                .await?;
            }
        }
    } else if kind == "reset" {
        let row = sqlx::query(
            "SELECT code_hash, issued_by, expires_at FROM reset_codes WHERE user_id = ?",
        )
        .bind(&user_id)
        .fetch_optional(&mut *tx)
        .await?;
        if let Some(r) = row
            && time::parse(&r.get::<String, _>("expires_at")).is_some_and(|e| e > now)
            && keys.code_matches("reset", &normalized, &r.get::<String, _>("code_hash"))
        {
            valid = true;
            issuer = Some(r.get("issued_by"));
            sqlx::query("DELETE FROM reset_codes WHERE user_id = ?")
                .bind(&user_id)
                .execute(&mut *tx)
                .await?;
        }
    }
    if !valid {
        recover_lock_state(&mut tx, &user_id, now, true).await?;
        tx.commit().await?;
        return Err(ApiError::unauthorized("recovery_invalid"));
    }
    if let Some(err) = session_blocked(&user.get::<String, _>("status")) {
        return Err(err);
    }
    check_web_grade(
        req.session,
        &user.get::<String, _>("role"),
        &user.get::<String, _>("status"),
    )?;
    let hash = password::hash(req.new_password)
        .await
        .map_err(ApiError::internal)?;
    sqlx::query("UPDATE users SET password_hash = ?, password_changed_at = ?, updated_at = ?, last_seen_at = ? WHERE id = ?")
        .bind(hash)
        .bind(&at)
        .bind(&at)
        .bind(&at)
        .bind(&user_id)
        .execute(&mut *tx)
        .await?;
    recover_lock_state(&mut tx, &user_id, now, false).await?;
    revoke_all_families(&mut tx, &user_id, &at).await?;
    match issuer {
        Some(by) => event(&mut tx, &user_id, "password_reset_by_admin", Some(&by), &at).await?,
        None => event(&mut tx, &user_id, "password_recovered", None, &at).await?,
    }
    let out = finish_login(
        &state,
        &mut tx,
        &user_id,
        &user.get::<String, _>("role"),
        (req.session, req.remember),
        session::device_label(&headers),
        user.get::<i64, _>("totp") == 1,
    )
    .await?;
    tx.commit().await?;
    Ok(out)
}
