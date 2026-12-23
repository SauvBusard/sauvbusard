ALTER TABLE users ADD COLUMN staff INTEGER NOT NULL DEFAULT 0 CHECK (staff IN (0, 1));
ALTER TABLE users ADD COLUMN home_commune_insee TEXT;
ALTER TABLE users ADD COLUMN home_commune_name TEXT;
ALTER TABLE users ADD COLUMN home_commune_lat REAL;
ALTER TABLE users ADD COLUMN home_commune_lon REAL;

CREATE TABLE field_days (
    id TEXT PRIMARY KEY,
    author_id TEXT REFERENCES users(id) ON DELETE SET NULL,
    seq INTEGER NOT NULL,
    day TEXT NOT NULL CHECK (length(day) = 10),
    km INTEGER NOT NULL DEFAULT 0 CHECK (km BETWEEN 0 AND 2000),
    duration_min INTEGER CHECK (duration_min IS NULL OR duration_min BETWEEN 0 AND 1440),
    mode TEXT NOT NULL DEFAULT 'car' CHECK (mode IN ('car', 'bike', 'foot', 'carpool_passenger')),
    sector_id TEXT REFERENCES sectors(id) ON DELETE SET NULL,
    notes TEXT NOT NULL DEFAULT '' CHECK (length(notes) <= 500),
    staff INTEGER NOT NULL DEFAULT 0 CHECK (staff IN (0, 1)),
    created_at TEXT NOT NULL,
    updated_at TEXT NOT NULL,
    deleted_at TEXT,
    updated_by TEXT
);
CREATE UNIQUE INDEX field_days_author_day ON field_days (author_id, day) WHERE deleted_at IS NULL AND author_id IS NOT NULL;
CREATE INDEX field_days_seq ON field_days (seq);
CREATE INDEX field_days_sector_day ON field_days (sector_id, day);

CREATE TABLE admin_events_new (
    id TEXT PRIMARY KEY,
    actor_id TEXT NOT NULL,
    actor_pseudonym TEXT NOT NULL,
    action TEXT NOT NULL CHECK (action IN ('user_approved', 'user_rejected', 'user_suspended', 'user_reactivated', 'user_deleted', 'role_changed', 'user_staff_changed', 'reset_code_issued', 'mfa_reset', 'content_deleted', 'content_restored', 'content_purged', 'content_updated', 'sector_created', 'sector_updated', 'sector_deleted', 'report_dismissed', 'report_actioned', 'snapshot_refreshed', 'membership_card_viewed', 'membership_card_verified', 'membership_card_requested')),
    target_type TEXT NOT NULL CHECK (target_type IN ('user', 'observation', 'nest', 'nest_visit', 'nest_chick', 'photo', 'video', 'field_day', 'sector', 'snapshot')),
    target_id TEXT NOT NULL,
    detail TEXT NOT NULL DEFAULT '{}' CHECK (json_valid(detail)),
    at TEXT NOT NULL
);
INSERT INTO admin_events_new SELECT id, actor_id, actor_pseudonym, action, target_type, target_id, detail, at FROM admin_events;
DROP TABLE admin_events;
ALTER TABLE admin_events_new RENAME TO admin_events;
CREATE INDEX admin_events_at ON admin_events (at);
CREATE INDEX admin_events_target ON admin_events (target_type, target_id);
