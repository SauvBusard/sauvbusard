-- no-transaction
PRAGMA foreign_keys = OFF;
-- The content history triggers read users: without the legacy rename the swap fails on their reference to the dropped table.
PRAGMA legacy_alter_table = ON;

BEGIN IMMEDIATE;

CREATE TABLE users_new (
    id TEXT PRIMARY KEY,
    pseudonym TEXT NOT NULL COLLATE NOCASE UNIQUE CHECK (length(pseudonym) BETWEEN 3 AND 32),
    display_name TEXT CHECK (display_name IS NULL OR length(display_name) <= 64),
    password_hash TEXT NOT NULL,
    role TEXT NOT NULL DEFAULT 'observer' CHECK (role IN ('observer', 'confirmed_observer', 'data_manager', 'admin')),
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
    mfa_lockouts INTEGER NOT NULL DEFAULT 0,
    membership_card_state TEXT NOT NULL DEFAULT 'not_required' CHECK (membership_card_state IN ('not_required', 'missing', 'submitted', 'verified', 'requested')),
    membership_card_key TEXT,
    membership_card_bytes INTEGER,
    membership_card_submitted_at TEXT,
    membership_card_resubmit_reason TEXT CHECK (membership_card_resubmit_reason IS NULL OR membership_card_resubmit_reason IN ('unreadable', 'invalid', 'expired')),
    membership_card_requested_at TEXT,
    membership_card_verified_at TEXT,
    membership_card_verified_by TEXT REFERENCES users(id) ON DELETE SET NULL,
    national_volunteer_id TEXT CHECK (national_volunteer_id IS NULL OR (length(national_volunteer_id) BETWEEN 1 AND 10 AND national_volunteer_id NOT GLOB '*[^0-9]*')),
    staff INTEGER NOT NULL DEFAULT 0 CHECK (staff IN (0, 1)),
    home_commune_insee TEXT,
    home_commune_name TEXT,
    home_commune_lat REAL,
    home_commune_lon REAL,
    CHECK ((totp_secret IS NULL) = (totp_enabled_at IS NULL)),
    CHECK ((deletion_requested_at IS NULL) = (deletion_due_at IS NULL) AND (deletion_requested_at IS NULL) = (deletion_mode IS NULL))
);

INSERT INTO users_new (id, pseudonym, display_name, password_hash, role, status, status_reason, status_changed_at, status_changed_by, registration_note, locale, totp_secret, totp_pending_secret, totp_enabled_at, totp_last_step, mfa_failures, mfa_failures_since, mfa_locked_until, recover_failures, recover_locked_until, password_changed_at, deletion_requested_at, deletion_due_at, deletion_mode, last_sync_at, created_at, updated_at, last_seen_at, mfa_lockouts, membership_card_state, membership_card_key, membership_card_bytes, membership_card_submitted_at, membership_card_resubmit_reason, membership_card_requested_at, membership_card_verified_at, membership_card_verified_by, national_volunteer_id, staff, home_commune_insee, home_commune_name, home_commune_lat, home_commune_lon)
SELECT id, pseudonym, display_name, password_hash,
    CASE role WHEN 'coordinator' THEN 'confirmed_observer' WHEN 'observer' THEN 'confirmed_observer' ELSE role END,
    status, status_reason, status_changed_at, status_changed_by, registration_note, locale, totp_secret, totp_pending_secret, totp_enabled_at, totp_last_step, mfa_failures, mfa_failures_since, mfa_locked_until, recover_failures, recover_locked_until, password_changed_at, deletion_requested_at, deletion_due_at, deletion_mode, last_sync_at, created_at, updated_at, last_seen_at, mfa_lockouts, membership_card_state, membership_card_key, membership_card_bytes, membership_card_submitted_at, membership_card_resubmit_reason, membership_card_requested_at, membership_card_verified_at, membership_card_verified_by, national_volunteer_id, staff, home_commune_insee, home_commune_name, home_commune_lat, home_commune_lon
FROM users;

DROP TABLE users;
ALTER TABLE users_new RENAME TO users;
CREATE INDEX users_status ON users (status, created_at);
CREATE INDEX users_last_seen ON users (last_seen_at);
CREATE INDEX users_deletion_due ON users (deletion_due_at);

PRAGMA foreign_key_check;

COMMIT;

PRAGMA foreign_keys = ON;
PRAGMA legacy_alter_table = OFF;
