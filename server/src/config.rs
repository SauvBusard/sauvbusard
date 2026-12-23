use clap::{Args, Parser, Subcommand, ValueEnum};
use std::path::PathBuf;

#[derive(Parser, Debug, Clone)]
#[command(name = "sauvbusard-server", version, about = "SauvBusard API server")]
pub struct Cli {
    #[command(flatten)]
    pub config: Config,
    #[command(subcommand)]
    pub command: Option<Command>,
}

#[derive(Subcommand, Debug, Clone)]
pub enum Command {
    Serve,
    Migrate,
    Seed {
        file: PathBuf,
    },
    Snapshot {
        #[arg(long)]
        out: PathBuf,
    },
    CreateAdmin {
        #[arg(long)]
        pseudonym: String,
        #[arg(
            long,
            conflicts_with = "password_stdin",
            required_unless_present = "password_stdin"
        )]
        password: Option<String>,
        #[arg(long)]
        password_stdin: bool,
    },
    ResetPassword {
        #[arg(long)]
        pseudonym: String,
    },
    #[command(name = "reset-2fa")]
    Reset2fa {
        #[arg(long)]
        pseudonym: String,
    },
    Purge,
    Healthcheck,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq, ValueEnum)]
pub enum PhotoStoreKind {
    Fs,
    S3,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq, ValueEnum)]
pub enum ApnsEnv {
    Production,
    Sandbox,
}

#[derive(Args, Debug, Clone)]
pub struct Config {
    #[arg(long, env = "BIND_ADDR", default_value = "0.0.0.0:8787")]
    pub bind_addr: String,
    #[arg(long, env = "DATABASE_URL", default_value = "sqlite://data/busard.db")]
    pub database_url: String,
    #[arg(long, env = "JWT_SECRET", hide_env_values = true)]
    pub jwt_secret: Option<String>,
    #[arg(long, env = "PHOTO_STORE", value_enum, default_value = "fs")]
    pub photo_store: PhotoStoreKind,
    #[arg(long, env = "PHOTO_DIR", default_value = "data/photos")]
    pub photo_dir: PathBuf,
    #[arg(long, env = "S3_ENDPOINT")]
    pub s3_endpoint: Option<String>,
    #[arg(long, env = "S3_BUCKET")]
    pub s3_bucket: Option<String>,
    #[arg(long, env = "S3_REGION")]
    pub s3_region: Option<String>,
    #[arg(long, env = "S3_ACCESS_KEY", hide_env_values = true)]
    pub s3_access_key: Option<String>,
    #[arg(long, env = "S3_SECRET_KEY", hide_env_values = true)]
    pub s3_secret_key: Option<String>,
    #[arg(long, env = "SNAPSHOT_DIR", default_value = "data/snapshot")]
    pub snapshot_dir: PathBuf,
    #[arg(long, env = "SNAPSHOT_INTERVAL_H", default_value_t = 24)]
    pub snapshot_interval_h: u64,
    #[arg(long, env = "SNAPSHOT_SALT", hide_env_values = true)]
    pub snapshot_salt: Option<String>,
    #[arg(long, env = "BLUR_GRID_M", default_value_t = 5000)]
    pub blur_grid_m: u32,
    #[arg(long, env = "PRIVACY_POLICY_VERSION", default_value = "2026-12-24")]
    pub privacy_policy_version: String,
    #[arg(long, env = "ACCESS_TOKEN_TTL_S", default_value_t = 900)]
    pub access_token_ttl_s: u64,
    #[arg(
        long,
        env = "DATA_CONTROLLER",
        default_value = "LPO Meurthe-et-Moselle, Meuse, Vosges (association locale LPO)"
    )]
    pub data_controller: String,
    #[arg(long, env = "PRIVACY_CONTACT_EMAIL", default_value = "")]
    pub privacy_contact_email: String,
    #[arg(long, env = "CORS_ORIGINS", value_delimiter = ',')]
    pub cors_origins: Vec<String>,
    #[arg(long, env = "AUTH_RATE_LIMIT_PER_MIN", default_value_t = 10)]
    pub auth_rate_limit_per_min: u32,
    #[arg(long, env = "TRUSTED_PROXIES", value_delimiter = ',')]
    pub trusted_proxies: Vec<String>,
    #[arg(long, env = "CLIENT_IP_HEADER")]
    pub client_ip_header: Option<String>,
    #[arg(long, env = "ACCOUNT_SECRETS_KEY", hide_env_values = true)]
    pub account_secrets_key: Option<String>,
    #[arg(long, env = "REGISTRATION_OPEN", default_value_t = true, action = clap::ArgAction::Set)]
    pub registration_open: bool,
    #[arg(long, env = "REGISTRATION_REQUIRES_MEMBERSHIP_CARD", default_value_t = true, action = clap::ArgAction::Set)]
    pub registration_requires_membership_card: bool,
    #[arg(long, env = "ACCOUNT_DELETION_GRACE_DAYS", default_value_t = 28)]
    pub account_deletion_grace_days: u32,
    #[arg(long, env = "WEB_SESSION_TTL_H", default_value_t = 24)]
    pub web_session_ttl_h: u64,
    #[arg(long, env = "WEB_SESSION_REMEMBER_DAYS", default_value_t = 30)]
    pub web_session_remember_days: u64,
    #[arg(long, env = "TERMS_VERSION", default_value = "2026-12-21")]
    pub terms_version: String,
    #[arg(long, env = "SUPPORT_CONTACT")]
    pub support_contact: Option<String>,
    #[arg(
        long,
        env = "VIDEO_QUOTA_BYTES_PER_USER",
        default_value_t = 536_870_912
    )]
    pub video_quota_bytes_per_user: u64,
    #[arg(
        long,
        env = "PHOTO_QUOTA_BYTES_PER_USER",
        default_value_t = 2_147_483_648
    )]
    pub photo_quota_bytes_per_user: u64,
    #[arg(
        long,
        env = "MEDIA_STORAGE_MAX_BYTES",
        default_value_t = 21_474_836_480
    )]
    pub media_storage_max_bytes: u64,
    #[arg(long, env = "MEDIA_UPLOAD_DIR", default_value = "data/uploads")]
    pub media_upload_dir: PathBuf,
    #[arg(long, env = "MEDIA_UPLOAD_TTL_H", default_value_t = 24)]
    pub media_upload_ttl_h: u64,
    #[arg(long, env = "MEDIA_URL_TTL_S", default_value_t = 3600)]
    pub media_url_ttl_s: u64,
    #[arg(long, env = "LITESTREAM_METRICS_URL")]
    pub litestream_metrics_url: Option<String>,
    #[arg(long, env = "FEEDBACK_GITHUB_TOKEN", hide_env_values = true)]
    pub feedback_github_token: Option<String>,
    #[arg(
        long,
        env = "FEEDBACK_GITHUB_REPO",
        default_value = "SauvBusard/sauvbusard"
    )]
    pub feedback_github_repo: String,
    #[arg(
        long,
        env = "FEEDBACK_GITHUB_API",
        default_value = "https://api.github.com"
    )]
    pub feedback_github_api: String,
    #[arg(long, env = "APNS_KEY_P8", hide_env_values = true)]
    pub apns_key_p8: Option<String>,
    #[arg(long, env = "APNS_KEY_ID")]
    pub apns_key_id: Option<String>,
    #[arg(long, env = "APNS_TEAM_ID")]
    pub apns_team_id: Option<String>,
    #[arg(long, env = "APNS_TOPIC", default_value = "org.sauvbusard.app")]
    pub apns_topic: String,
    #[arg(long, env = "APNS_ENV", value_enum, default_value = "production")]
    pub apns_env: ApnsEnv,
    #[arg(long, env = "APNS_BASE_URL")]
    pub apns_base_url: Option<String>,
    #[arg(long, env = "FCM_SERVICE_ACCOUNT_JSON", hide_env_values = true)]
    pub fcm_service_account_json: Option<String>,
    #[arg(long, env = "FCM_BASE_URL")]
    pub fcm_base_url: Option<String>,
    #[arg(long, env = "FCM_TOKEN_URL")]
    pub fcm_token_url: Option<String>,
}

impl Config {
    pub fn validate_for_serve(&self) -> Result<(), String> {
        match &self.jwt_secret {
            Some(s) if s.len() >= 32 => {}
            _ => return Err("JWT_SECRET must be set and at least 32 bytes long".into()),
        }
        if self.photo_store == PhotoStoreKind::S3
            && (self.s3_bucket.is_none()
                || self.s3_access_key.is_none()
                || self.s3_secret_key.is_none())
        {
            return Err(
                "PHOTO_STORE=s3 requires S3_BUCKET, S3_ACCESS_KEY and S3_SECRET_KEY".into(),
            );
        }
        if self.blur_grid_m == 0 {
            return Err("BLUR_GRID_M must be positive".into());
        }
        if self.media_upload_ttl_h == 0 || self.media_url_ttl_s == 0 {
            return Err("MEDIA_UPLOAD_TTL_H and MEDIA_URL_TTL_S must be positive".into());
        }
        crate::auth::client_ip::ClientIpPolicy::parse(
            &self.trusted_proxies,
            self.client_ip_header.as_deref(),
        )?;
        self.validate_account_settings()
    }

    pub fn validate_account_settings(&self) -> Result<(), String> {
        match &self.account_secrets_key {
            Some(k) => {
                crate::auth::crypto::AccountKeys::from_base64(k)?;
            }
            None => return Err("ACCOUNT_SECRETS_KEY must be set (32 bytes, base64)".into()),
        }
        if !(1..=28).contains(&self.account_deletion_grace_days) {
            return Err("ACCOUNT_DELETION_GRACE_DAYS must be between 1 and 28".into());
        }
        if self.web_session_ttl_h == 0 {
            return Err("WEB_SESSION_TTL_H must be positive".into());
        }
        if self.web_session_remember_days == 0 {
            return Err("WEB_SESSION_REMEMBER_DAYS must be positive".into());
        }
        Ok(())
    }

    pub fn support_contact(&self) -> &str {
        self.support_contact
            .as_deref()
            .filter(|c| !c.is_empty())
            .unwrap_or(&self.privacy_contact_email)
    }

    pub fn feedback_enabled(&self) -> bool {
        self.feedback_github_token
            .as_deref()
            .is_some_and(|t| !t.is_empty())
    }

    pub fn jwt_secret_bytes(&self) -> &[u8] {
        self.jwt_secret.as_deref().unwrap_or("").as_bytes()
    }
}
