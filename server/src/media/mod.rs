pub mod jpeg;
pub mod mp4;
pub mod sign;
pub mod upload;

use crate::config::Config;
use crate::error::ApiError;
use axum::http::StatusCode;
use serde_json::{Value, json};

pub const PHOTO_MAX_LONG_SIDE: u32 = 2048;
pub const PHOTO_MIN_SHORT_SIDE: u32 = 64;
pub const PHOTO_MAX_BYTES: usize = 1_572_864;
pub const THUMB_MAX_LONG_SIDE: u32 = 400;
pub const THUMB_MAX_BYTES: usize = 102_400;
pub const POSTER_MAX_LONG_SIDE: u32 = 1280;
pub const POSTER_MAX_BYTES: usize = 307_200;
pub const PHOTO_MAX_PER_OBSERVATION: i64 = 6;
pub const PHOTO_MAX_PER_NEST: i64 = 12;
pub const VIDEO_MAX_PER_OBSERVATION: i64 = 1;
pub const VIDEO_MAX_PER_NEST: i64 = 2;
pub const VIDEO_MAX_LONG_SIDE: u32 = 1920;
pub const VIDEO_MAX_SHORT_SIDE: u32 = 1080;
pub const VIDEO_MAX_BYTES: u64 = 16_777_216;
pub const VIDEO_CHUNK_BYTES: usize = 1_048_576;
pub const VIDEO_MIN_DURATION_MS: u64 = 1000;
pub const VIDEO_MAX_DURATION_MS: u64 = 30_500;
pub const VIDEO_MAX_FPS: f64 = 30.5;
pub const VIDEO_MAX_BITRATE_BPS: f64 = 4_000_000.0;

#[derive(Debug)]
pub struct MediaError {
    pub status: StatusCode,
    pub code: &'static str,
    pub detail: String,
}

impl MediaError {
    pub fn new(status: StatusCode, code: &'static str, detail: impl Into<String>) -> Self {
        Self {
            status,
            code,
            detail: detail.into(),
        }
    }

    pub fn unprocessable(code: &'static str, detail: impl Into<String>) -> Self {
        Self::new(StatusCode::UNPROCESSABLE_ENTITY, code, detail)
    }

    pub fn unsupported(detail: impl Into<String>) -> Self {
        Self::unprocessable("media_unsupported_format", detail)
    }

    pub fn too_large(detail: impl Into<String>) -> Self {
        Self::new(StatusCode::PAYLOAD_TOO_LARGE, "media_too_large", detail)
    }
}

impl From<MediaError> for ApiError {
    fn from(e: MediaError) -> Self {
        ApiError::code(e.status, e.code).detail(e.detail)
    }
}

pub fn limits(config: &Config) -> Value {
    json!({
        "photo_max_long_side": PHOTO_MAX_LONG_SIDE,
        "photo_min_short_side": PHOTO_MIN_SHORT_SIDE,
        "photo_max_bytes": PHOTO_MAX_BYTES,
        "thumb_max_long_side": THUMB_MAX_LONG_SIDE,
        "thumb_max_bytes": THUMB_MAX_BYTES,
        "photo_max_per_observation": PHOTO_MAX_PER_OBSERVATION,
        "photo_max_per_nest": PHOTO_MAX_PER_NEST,
        "video_max_long_side": VIDEO_MAX_LONG_SIDE,
        "video_max_short_side": VIDEO_MAX_SHORT_SIDE,
        "video_max_fps": 30,
        "video_min_duration_ms": VIDEO_MIN_DURATION_MS,
        "video_max_duration_ms": 30_000,
        "video_target_bitrate_bps": 3_000_000,
        "video_max_bitrate_bps": 4_000_000,
        "video_max_bytes": VIDEO_MAX_BYTES,
        "video_audio": false,
        "video_max_per_observation": VIDEO_MAX_PER_OBSERVATION,
        "video_max_per_nest": VIDEO_MAX_PER_NEST,
        "video_chunk_bytes": VIDEO_CHUNK_BYTES,
        "poster_max_long_side": POSTER_MAX_LONG_SIDE,
        "poster_max_bytes": POSTER_MAX_BYTES,
        "video_quota_bytes_per_user": config.video_quota_bytes_per_user,
        "photo_quota_bytes_per_user": config.photo_quota_bytes_per_user,
    })
}

pub fn video_key(id: &str) -> String {
    format!("videos/{id}.mp4")
}

pub fn poster_key(id: &str) -> String {
    format!("videos/{id}_poster.jpg")
}

pub fn poster_thumb_key(id: &str) -> String {
    format!("videos/{id}_poster_thumb.jpg")
}

pub fn membership_card_policy(config: &Config) -> Value {
    json!({
        "required": config.registration_requires_membership_card,
        "max_bytes": PHOTO_MAX_BYTES,
        "max_long_side": PHOTO_MAX_LONG_SIDE,
        "min_short_side": PHOTO_MIN_SHORT_SIDE,
        "resubmit_reasons": crate::domain::reference::RESUBMIT_REASONS
            .iter()
            .map(|(c, l)| json!({ "code": c, "label_fr": l }))
            .collect::<Vec<_>>(),
    })
}
