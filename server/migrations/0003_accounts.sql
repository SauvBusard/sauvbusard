-- no-transaction
PRAGMA foreign_keys = OFF;

BEGIN IMMEDIATE;

CREATE TABLE users_new (
    id TEXT PRIMARY KEY,
    pseudonym TEXT NOT NULL COLLATE NOCASE UNIQUE CHECK (length(pseudonym) BETWEEN 3 AND 32),
    display_name TEXT CHECK (display_name IS NULL OR length(display_name) <= 64),
    password_hash TEXT NOT NULL,
    role TEXT NOT NULL DEFAULT 'observer' CHECK (role IN ('observer', 'coordinator', 'admin')),
    status TEXT NOT NULL DEFAULT 'pending' CHECK (status IN ('pending', 'active', 'rejected', 'suspended')),
    status_reason TEXT CHECK (status_reason IS NULL OR length(status_reason) <= 280),
    status_changed_at TEXT,
    status_changed_by TEXT,
    registration_note TEXT CHECK (registration_note IS NULL OR length(registration_note) <= 280),
    locale TEXT NOT NULL DEFAULT 'fr',
    totp_secret TEXT,
    totp_pending_secret TEXT,
    totp_enabled_at TEXT,
    totp_last_step INTEGER,
    mfa_failures INTEGER NOT NULL DEFAULT 0,
    mfa_failures_since TEXT,
    mfa_locked_until TEXT,
    recover_failures INTEGER NOT NULL DEFAULT 0,
    recover_locked_until TEXT,
    password_changed_at TEXT,
    deletion_requested_at TEXT,
    deletion_due_at TEXT,
    deletion_mode TEXT CHECK (deletion_mode IS NULL OR deletion_mode IN ('anonymise', 'delete')),
    last_sync_at TEXT,
    created_at TEXT NOT NULL,
    updated_at TEXT NOT NULL,
    last_seen_at TEXT NOT NULL,
    CHECK ((totp_secret IS NULL) = (totp_enabled_at IS NULL)),
    CHECK ((deletion_requested_at IS NULL) = (deletion_due_at IS NULL) AND (deletion_requested_at IS NULL) = (deletion_mode IS NULL))
);

INSERT INTO users_new (id, pseudonym, display_name, password_hash, role, status, status_changed_at, locale, created_at, updated_at, last_seen_at)
SELECT id, pseudonym, display_name, password_hash, role, 'active', created_at, locale, created_at, updated_at, last_seen_at FROM users;

DROP TABLE users;
ALTER TABLE users_new RENAME TO users;
CREATE INDEX users_status ON users (status, created_at);
CREATE INDEX users_last_seen ON users (last_seen_at);
CREATE INDEX users_deletion_due ON users (deletion_due_at);

ALTER TABLE refresh_tokens ADD COLUMN mfa INTEGER NOT NULL DEFAULT 0 CHECK (mfa IN (0, 1));
ALTER TABLE refresh_tokens ADD COLUMN web INTEGER NOT NULL DEFAULT 0 CHECK (web IN (0, 1));
ALTER TABLE refresh_tokens ADD COLUMN family_expires_at TEXT;

CREATE TABLE recovery_codes (
    user_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    code_hash TEXT NOT NULL,
    created_at TEXT NOT NULL,
    used_at TEXT,
    PRIMARY KEY (user_id, code_hash)
);

CREATE TABLE reset_codes (
    user_id TEXT PRIMARY KEY REFERENCES users(id) ON DELETE CASCADE,
    code_hash TEXT NOT NULL,
    issued_by TEXT NOT NULL,
    issued_at TEXT NOT NULL,
    expires_at TEXT NOT NULL
);

CREATE TABLE account_events (
    id TEXT PRIMARY KEY,
    user_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    kind TEXT NOT NULL CHECK (kind IN ('registered', 'approved', 'rejected', 'suspended', 'reactivated', 'password_changed', 'password_recovered', 'password_reset_by_admin', 'reset_code_issued', 'recovery_codes_regenerated', 'mfa_enabled', 'mfa_disabled', 'mfa_reset_by_admin', 'role_changed', 'deletion_requested', 'deletion_cancelled', 'content_moderated')),
    actor_id TEXT,
    at TEXT NOT NULL
);
CREATE INDEX account_events_user ON account_events (user_id, at);

CREATE TABLE admin_events (
    id TEXT PRIMARY KEY,
    actor_id TEXT NOT NULL,
    actor_pseudonym TEXT NOT NULL,
    action TEXT NOT NULL CHECK (action IN ('user_approved', 'user_rejected', 'user_suspended', 'user_reactivated', 'user_deleted', 'role_changed', 'reset_code_issued', 'mfa_reset', 'content_deleted', 'content_restored', 'content_purged', 'sector_created', 'sector_updated', 'sector_deleted', 'report_dismissed', 'report_actioned')),
    target_type TEXT NOT NULL CHECK (target_type IN ('user', 'observation', 'nest', 'nest_visit', 'nest_chick', 'photo', 'video', 'sector')),
    target_id TEXT NOT NULL,
    detail TEXT NOT NULL DEFAULT '{}' CHECK (json_valid(detail)),
    at TEXT NOT NULL
);
CREATE INDEX admin_events_at ON admin_events (at);
CREATE INDEX admin_events_target ON admin_events (target_type, target_id);

ALTER TABLE photos ADD COLUMN deleted_at TEXT;
CREATE INDEX photos_deleted ON photos (deleted_at);
CREATE INDEX videos_deleted ON videos (deleted_at);
CREATE INDEX observations_deleted ON observations (deleted_at);
CREATE INDEX nests_deleted ON nests (deleted_at);

PRAGMA foreign_key_check;

COMMIT;

PRAGMA foreign_keys = ON;
