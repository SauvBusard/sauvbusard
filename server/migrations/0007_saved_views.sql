CREATE TABLE saved_views (
    id TEXT PRIMARY KEY,
    user_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    kind TEXT NOT NULL CHECK (kind IN ('map', 'observations', 'nests', 'media', 'analysis', 'sql', 'admin_users', 'admin_trash', 'admin_events')),
    name TEXT NOT NULL CHECK (length(name) BETWEEN 1 AND 80),
    state TEXT NOT NULL CHECK (length(state) <= 20000),
    pinned INTEGER NOT NULL DEFAULT 0 CHECK (pinned IN (0, 1)),
    created_at TEXT NOT NULL,
    updated_at TEXT NOT NULL
);
CREATE INDEX saved_views_user ON saved_views (user_id, updated_at);
CREATE INDEX observations_author_observed ON observations (author_id, observed_at);
CREATE INDEX nests_updated_at ON nests (updated_at);
CREATE INDEX nests_species_status ON nests (species, status);
CREATE INDEX photos_created ON photos (created_at, id);
CREATE INDEX videos_created ON videos (created_at, id);

CREATE TABLE admin_events_new (
    id TEXT PRIMARY KEY,
    actor_id TEXT NOT NULL,
    actor_pseudonym TEXT NOT NULL,
    action TEXT NOT NULL CHECK (action IN ('user_approved', 'user_rejected', 'user_suspended', 'user_reactivated', 'user_deleted', 'role_changed', 'reset_code_issued', 'mfa_reset', 'content_deleted', 'content_restored', 'content_purged', 'sector_created', 'sector_updated', 'sector_deleted', 'report_dismissed', 'report_actioned', 'snapshot_refreshed')),
    target_type TEXT NOT NULL CHECK (target_type IN ('user', 'observation', 'nest', 'nest_visit', 'nest_chick', 'photo', 'video', 'sector', 'snapshot')),
    target_id TEXT NOT NULL,
    detail TEXT NOT NULL DEFAULT '{}' CHECK (json_valid(detail)),
    at TEXT NOT NULL
);
INSERT INTO admin_events_new SELECT id, actor_id, actor_pseudonym, action, target_type, target_id, detail, at FROM admin_events;
DROP TABLE admin_events;
ALTER TABLE admin_events_new RENAME TO admin_events;
CREATE INDEX admin_events_at ON admin_events (at);
CREATE INDEX admin_events_target ON admin_events (target_type, target_id);
