use sqlx::{Row, SqliteConnection};

#[derive(Debug, Clone, Copy, PartialEq, Eq, PartialOrd, Ord)]
pub enum Role {
    Observer,
    ConfirmedObserver,
    DataManager,
    Admin,
}

impl Role {
    pub const ALL: [Role; 4] = [
        Role::Observer,
        Role::ConfirmedObserver,
        Role::DataManager,
        Role::Admin,
    ];

    pub fn parse(s: &str) -> Role {
        Role::from_code(s).unwrap_or(Role::Observer)
    }

    pub fn from_code(s: &str) -> Option<Role> {
        Role::ALL.into_iter().find(|r| r.as_str() == s)
    }

    pub fn as_str(&self) -> &'static str {
        match self {
            Role::Observer => "observer",
            Role::ConfirmedObserver => "confirmed_observer",
            Role::DataManager => "data_manager",
            Role::Admin => "admin",
        }
    }

    pub fn can_hold_sectors(&self) -> bool {
        *self >= Role::ConfirmedObserver
    }
}

#[derive(Debug, Clone)]
pub struct Actor {
    pub id: String,
    pub pseudonym: String,
    pub role: Role,
    pub sectors: Vec<String>,
    pub mfa: bool,
    pub sid: String,
    pub via: &'static str,
    pub web: bool,
}

impl Actor {
    pub fn anonymous() -> Actor {
        Actor {
            id: String::new(),
            pseudonym: String::new(),
            role: Role::Observer,
            sectors: Vec::new(),
            mfa: false,
            sid: String::new(),
            via: "system",
            web: false,
        }
    }

    pub fn is_admin(&self) -> bool {
        self.role == Role::Admin
    }

    pub fn has_grade(&self, grade: Role) -> bool {
        self.role >= grade
    }

    pub fn require_grade(&self, grade: Role) -> Result<(), crate::error::ApiError> {
        if self.has_grade(grade) {
            Ok(())
        } else {
            Err(crate::error::ApiError::grade_insufficient(grade))
        }
    }

    pub fn require_admin_session(&self) -> Result<(), crate::error::ApiError> {
        use crate::error::ApiError;
        if !self.is_admin() {
            Err(ApiError::forbidden("forbidden"))
        } else if !self.mfa {
            Err(ApiError::forbidden("mfa_enrolment_required"))
        } else {
            Ok(())
        }
    }

    pub fn edits_any_content(&self) -> bool {
        self.has_grade(Role::DataManager)
    }

    pub fn can_edit_any_content(&self) -> bool {
        self.manages_content()
    }

    pub fn require_content_session(&self) -> Result<(), crate::error::ApiError> {
        self.require_grade(Role::DataManager)?;
        if self.mfa {
            Ok(())
        } else {
            Err(crate::error::ApiError::forbidden("mfa_enrolment_required"))
        }
    }

    pub fn guard_any_content(
        &self,
        author_id: Option<&str>,
    ) -> Result<bool, crate::error::ApiError> {
        self.guard_foreign_content(author_id, None)
    }

    pub fn guard_foreign_content(
        &self,
        author_id: Option<&str>,
        sector_id: Option<&str>,
    ) -> Result<bool, crate::error::ApiError> {
        let foreign =
            self.edits_any_content() && !self.is_author(author_id) && !self.coordinates(sector_id);
        if foreign && !self.mfa {
            return Err(crate::error::ApiError::forbidden("mfa_enrolment_required"));
        }
        Ok(foreign)
    }

    pub fn is_author(&self, author_id: Option<&str>) -> bool {
        !self.id.is_empty() && author_id == Some(self.id.as_str())
    }

    pub fn coordinates(&self, sector_id: Option<&str>) -> bool {
        self.role.can_hold_sectors()
            && sector_id.is_some_and(|s| self.sectors.iter().any(|x| x == s))
    }

    pub fn admin_session(&self) -> bool {
        self.is_admin() && self.mfa
    }

    pub fn manages_content(&self) -> bool {
        self.has_grade(Role::DataManager) && self.mfa
    }

    pub fn privileged_on(&self, sector_id: Option<&str>) -> bool {
        self.manages_content() || self.coordinates(sector_id)
    }

    pub fn can_edit_in(&self, sector_id: Option<&str>) -> bool {
        self.can_edit_any_content() || self.coordinates(sector_id)
    }

    pub fn can_edit(&self, author_id: Option<&str>, sector_id: Option<&str>) -> bool {
        self.is_author(author_id) || self.can_edit_in(sector_id)
    }
}

pub async fn load_actor(
    conn: &mut SqliteConnection,
    id: &str,
) -> Result<Option<Actor>, sqlx::Error> {
    let Some(row) = sqlx::query("SELECT id, pseudonym, role FROM users WHERE id = ?")
        .bind(id)
        .fetch_optional(&mut *conn)
        .await?
    else {
        return Ok(None);
    };
    let sectors: Vec<String> =
        sqlx::query_scalar("SELECT sector_id FROM sector_coordinators WHERE user_id = ?")
            .bind(id)
            .fetch_all(&mut *conn)
            .await?;
    let role = Role::parse(row.get::<String, _>("role").as_str());
    Ok(Some(Actor {
        id: row.get("id"),
        pseudonym: row.get("pseudonym"),
        role,
        sectors: if role.can_hold_sectors() {
            sectors
        } else {
            Vec::new()
        },
        mfa: false,
        sid: String::new(),
        via: "system",
        web: false,
    }))
}
