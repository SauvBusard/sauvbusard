use axum::Json;
use axum::http::{HeaderValue, StatusCode, header};
use axum::response::{IntoResponse, Response};
use serde::Serialize;
use serde_json::{Value, json};

#[derive(Debug, Clone, Serialize)]
pub struct FieldError {
    pub field: String,
    pub message: String,
}

impl FieldError {
    pub fn new(field: impl Into<String>, message: impl Into<String>) -> Self {
        Self {
            field: field.into(),
            message: message.into(),
        }
    }
}

#[derive(Debug, Clone)]
pub struct ApiError {
    pub status: StatusCode,
    pub code: &'static str,
    pub detail: Option<String>,
    pub errors: Vec<FieldError>,
    pub server_record: Option<Box<Value>>,
    pub last_edit: Option<Box<(String, Option<String>)>>,
    pub retry_after: Option<u64>,
    pub upload_offset: Option<u64>,
    pub required_grade: Option<crate::domain::actor::Role>,
}

pub type ApiResult<T> = Result<T, ApiError>;

fn title(code: &str) -> &'static str {
    match code {
        "unauthorized" => "Authentication required",
        "token_expired" => "Access token expired",
        "invalid_credentials" => "Invalid credentials",
        "refresh_invalid" => "Invalid refresh token",
        "refresh_reused" => "Refresh token reuse detected",
        "forbidden" => "Forbidden",
        "own_observation" => "Cannot vote on your own observation",
        "self_endorsement" => "Cannot endorse yourself",
        "not_found" => "Not found",
        "pseudonym_taken" => "Pseudonym already taken",
        "email_taken" => "Email address already used",
        "field_day_exists" => "A field day already exists on this date",
        "stale" => "A newer version exists on the server",
        "cursor_expired" => "Cursor expired",
        "payload_too_large" => "Payload too large",
        "validation" => "Validation failed",
        "invalid_transition" => "Invalid status transition",
        "consent_version_mismatch" => "Privacy policy version mismatch",
        "rate_limited" => "Too many requests",
        "not_implemented" => "Not implemented",
        "account_pending" => "Account awaiting approval",
        "account_rejected" => "Account rejected",
        "account_suspended" => "Account suspended",
        "account_deletion_pending" => "Account deletion pending",
        "mfa_invalid" => "Invalid two-factor code",
        "mfa_locked" => "Two-factor authentication locked",
        "mfa_enrolment_required" => "Two-factor session required",
        "grade_insufficient" => "Grade insufficient",
        "recovery_invalid" => "Invalid recovery code",
        "recovery_locked" => "Recovery locked",
        "registration_closed" => "Registration closed",
        "media_unsupported_format" => "Unsupported media format",
        "media_dimensions_exceeded" => "Media dimensions out of limits",
        "media_orientation_not_applied" => "Image orientation not applied",
        "media_thumbnail_mismatch" => "Thumbnail does not match the image",
        "media_too_large" => "Media too large",
        "media_limit_reached" => "Media limit reached",
        "video_codec_unsupported" => "Video codec not supported",
        "video_extra_tracks" => "Video has extra tracks",
        "video_too_long" => "Video too long",
        "video_too_short" => "Video too short",
        "video_frame_rate_exceeded" => "Video frame rate too high",
        "video_bitrate_exceeded" => "Video bitrate too high",
        "video_quota_exceeded" => "Video quota exceeded",
        "photo_quota_exceeded" => "Photo quota exceeded",
        "storage_full" => "Media storage full",
        "upload_offset_mismatch" => "Upload offset mismatch",
        "upload_checksum_mismatch" => "Upload checksum mismatch",
        "token_limit_reached" => "Personal access token limit reached",
        "geo_unavailable" => "Boundary service unavailable",
        "device_limit_reached" => "Push device limit reached",
        "no_push_device" => "No push device registered",
        "notification_duplicate" => "Notification already sent",
        _ => "Internal error",
    }
}

impl ApiError {
    pub fn new(status: StatusCode, code: &'static str) -> Self {
        Self {
            status,
            code,
            detail: None,
            errors: Vec::new(),
            server_record: None,
            last_edit: None,
            retry_after: None,
            upload_offset: None,
            required_grade: None,
        }
    }

    pub fn detail(mut self, detail: impl Into<String>) -> Self {
        self.detail = Some(detail.into());
        self
    }

    pub fn unauthorized(code: &'static str) -> Self {
        Self::new(StatusCode::UNAUTHORIZED, code)
    }

    pub fn forbidden(code: &'static str) -> Self {
        Self::new(StatusCode::FORBIDDEN, code)
    }

    pub fn grade_insufficient(required: crate::domain::actor::Role) -> Self {
        let mut e = Self::forbidden("grade_insufficient");
        e.required_grade = Some(required);
        e
    }

    pub fn not_found() -> Self {
        Self::new(StatusCode::NOT_FOUND, "not_found")
    }

    pub fn conflict(code: &'static str) -> Self {
        Self::new(StatusCode::CONFLICT, code)
    }

    pub fn stale(record: Value) -> Self {
        let mut e = Self::new(StatusCode::CONFLICT, "stale");
        e.server_record = Some(Box::new(record));
        e
    }

    pub fn conflict_with(code: &'static str, record: Value) -> Self {
        let mut e = Self::new(StatusCode::CONFLICT, code);
        e.server_record = Some(Box::new(record));
        e
    }

    pub fn validation(errors: Vec<FieldError>) -> Self {
        let mut e = Self::new(StatusCode::UNPROCESSABLE_ENTITY, "validation");
        e.errors = errors;
        e
    }

    pub fn invalid(field: &str, message: &str) -> Self {
        Self::validation(vec![FieldError::new(field, message)])
    }

    pub fn code(status: StatusCode, code: &'static str) -> Self {
        Self::new(status, code)
    }

    pub fn rate_limited(retry_after: u64) -> Self {
        let mut e = Self::new(StatusCode::TOO_MANY_REQUESTS, "rate_limited");
        e.retry_after = Some(retry_after);
        e
    }

    pub fn locked(code: &'static str, retry_after: u64) -> Self {
        let mut e = Self::new(StatusCode::TOO_MANY_REQUESTS, code);
        e.retry_after = Some(retry_after);
        e
    }

    pub fn offset_mismatch(received: u64) -> Self {
        let mut e = Self::conflict("upload_offset_mismatch");
        e.upload_offset = Some(received);
        e
    }

    pub fn too_large() -> Self {
        Self::new(StatusCode::PAYLOAD_TOO_LARGE, "payload_too_large")
    }

    pub fn not_implemented() -> Self {
        Self::new(StatusCode::NOT_IMPLEMENTED, "not_implemented")
    }

    pub fn internal(err: impl std::fmt::Display) -> Self {
        tracing::error!(error = %err, "internal error");
        Self::new(StatusCode::INTERNAL_SERVER_ERROR, "internal")
    }

    pub fn problem(&self) -> Value {
        let mut v = json!({
            "type": "about:blank",
            "title": title(self.code),
            "status": self.status.as_u16(),
            "code": self.code,
        });
        let o = v.as_object_mut().expect("object");
        if let Some(d) = &self.detail {
            o.insert("detail".into(), json!(d));
        }
        if !self.errors.is_empty() {
            o.insert("errors".into(), json!(self.errors));
        }
        if let Some(r) = &self.server_record {
            o.insert("server_record".into(), (**r).clone());
        }
        if let Some(g) = self.required_grade {
            o.insert("required_grade".into(), json!(g.as_str()));
        }
        if let Some((at, by)) = self.last_edit.as_deref() {
            o.insert("updated_at".into(), json!(at));
            o.insert("updated_by_pseudonym".into(), json!(by));
        }
        v
    }
}

impl IntoResponse for ApiError {
    fn into_response(self) -> Response {
        let body = serde_json::to_vec(&self.problem()).unwrap_or_default();
        let mut res = (self.status, body).into_response();
        res.headers_mut().insert(
            header::CONTENT_TYPE,
            HeaderValue::from_static("application/problem+json"),
        );
        if let Some(o) = self.upload_offset {
            res.headers_mut()
                .insert("upload-offset", HeaderValue::from(o));
        }
        if let Some(r) = self.retry_after
            && let Ok(v) = HeaderValue::from_str(&r.to_string())
        {
            res.headers_mut().insert(header::RETRY_AFTER, v);
        }
        res
    }
}

impl From<sqlx::Error> for ApiError {
    fn from(e: sqlx::Error) -> Self {
        Self::internal(e)
    }
}

pub fn json_ok<T: Serialize>(v: &T) -> Response {
    Json(v).into_response()
}
