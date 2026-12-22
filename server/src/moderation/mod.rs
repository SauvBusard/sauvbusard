pub mod guard;
pub mod shape;

use crate::domain::reference::Codes;
use sqlx::SqliteConnection;

pub const REVIEW_THRESHOLD: i64 = 3;
pub const REPORTS_PER_DAY: i64 = 20;
pub const MAX_BLOCKS: i64 = 500;
pub const COMMENT_MAX: usize = 500;
pub const RESPONSE_HOURS: i64 = 24;
pub const RESOLVED_RETENTION_DAYS: i64 = 365;
pub const HIDDEN_PSEUDONYM: &str = "Utilisateur masqué";

pub const REASONS: Codes = &[
    ("inappropriate", "Contenu choquant ou inapproprié"),
    ("harassment", "Harcèlement, insulte, menace"),
    (
        "personal_data",
        "Personne, plaque ou donnée personnelle visible",
    ),
    ("false_data", "Donnée fausse ou canular"),
    ("spam", "Publicité, hors sujet"),
    ("other", "Autre"),
];

pub fn reason_label(code: &str) -> &'static str {
    REASONS
        .iter()
        .find(|(c, _)| *c == code)
        .map_or("Autre", |(_, l)| *l)
}

#[derive(Clone, Copy, PartialEq, Eq, Debug)]
pub enum Target {
    Observation,
    Nest,
    Photo,
    Video,
    User,
}

impl Target {
    pub fn parse(s: &str) -> Option<Target> {
        [
            Target::Observation,
            Target::Nest,
            Target::Photo,
            Target::Video,
            Target::User,
        ]
        .into_iter()
        .find(|t| t.as_str() == s)
    }

    pub fn as_str(self) -> &'static str {
        match self {
            Target::Observation => "observation",
            Target::Nest => "nest",
            Target::Photo => "photo",
            Target::Video => "video",
            Target::User => "user",
        }
    }

    pub fn can_be_hidden(self) -> bool {
        self != Target::User
    }

    pub fn trash_kind(self) -> Option<crate::trash::Kind> {
        use crate::trash::Kind;
        match self {
            Target::Observation => Some(Kind::Observation),
            Target::Nest => Some(Kind::Nest),
            Target::Photo => Some(Kind::Photo),
            Target::Video => Some(Kind::Video),
            Target::User => None,
        }
    }
}

pub async fn is_blocked(
    conn: &mut SqliteConnection,
    blocker: &str,
    blocked: Option<&str>,
) -> Result<bool, sqlx::Error> {
    let Some(blocked) = blocked else {
        return Ok(false);
    };
    if blocker.is_empty() {
        return Ok(false);
    }
    let n: i64 = sqlx::query_scalar(
        "SELECT COUNT(*) FROM user_blocks WHERE blocker_id = ? AND blocked_id = ?",
    )
    .bind(blocker)
    .bind(blocked)
    .fetch_one(conn)
    .await?;
    Ok(n > 0)
}

pub async fn under_review(
    conn: &mut SqliteConnection,
    target: Target,
    id: &str,
) -> Result<bool, sqlx::Error> {
    if !target.can_be_hidden() {
        return Ok(false);
    }
    let n: i64 = sqlx::query_scalar(
        "SELECT COUNT(DISTINCT r.reporter_id) FROM reports r
         JOIN users u ON u.id = r.reporter_id AND u.status = 'active'
         WHERE r.target_type = ? AND r.target_id = ? AND r.status = 'open'",
    )
    .bind(target.as_str())
    .bind(id)
    .fetch_one(conn)
    .await?;
    Ok(n >= REVIEW_THRESHOLD)
}

pub async fn open_report_targets(conn: &mut SqliteConnection) -> Result<i64, sqlx::Error> {
    sqlx::query_scalar(
        "SELECT COUNT(*) FROM (SELECT DISTINCT target_type, target_id FROM reports WHERE status = 'open')",
    )
    .fetch_one(conn)
    .await
}
