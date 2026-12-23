use sqlx::{Row, SqliteConnection};

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Role {
    Observer,
    Coordinator,
    Admin,
}

impl Role {
    pub fn parse(s: &str) -> Role {
        match s {
            "admin" => Role::Admin,
            "coordinator" => Role::Coordinator,
            _ => Role::Observer,
        }
    }

    pub fn as_str(&self) -> &'static str {
        match self {
            Role::Observer => "observer",
            Role::Coordinator => "coordinator",
            Role::Admin => "admin",
        }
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
        }
    }

    pub fn is_admin(&self) -> bool {
        self.role == Role::Admin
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
        self.is_admin()
    }

    pub fn can_edit_any_content(&self) -> bool {
        self.edits_any_content() && self.mfa
    }

    pub fn guard_any_content(
        &self,
        author_id: Option<&str>,
    ) -> Result<bool, crate::error::ApiError> {
        let foreign = self.edits_any_content() && !self.is_author(author_id);
        if foreign && !self.mfa {
            return Err(crate::error::ApiError::forbidden("mfa_enrolment_required"));
        }
        Ok(foreign)
    }

    pub fn is_author(&self, author_id: Option<&str>) -> bool {
        !self.id.is_empty() && author_id == Some(self.id.as_str())
    }

    pub fn coordinates(&self, sector_id: Option<&str>) -> bool {
        self.role == Role::Coordinator
            && sector_id.is_some_and(|s| self.sectors.iter().any(|x| x == s))
    }

    pub fn admin_session(&self) -> bool {
        self.is_admin() && self.mfa
    }

    pub fn privileged_on(&self, sector_id: Option<&str>) -> bool {
        self.admin_session() || self.coordinates(sector_id)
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
        sectors: if role == Role::Coordinator {
            sectors
        } else {
            Vec::new()
        },
        mfa: false,
        sid: String::new(),
        via: "system",
    }))
}
