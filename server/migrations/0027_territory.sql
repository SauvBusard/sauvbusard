CREATE TABLE admin_events_new (
    id TEXT PRIMARY KEY,
    actor_id TEXT NOT NULL,
    actor_pseudonym TEXT NOT NULL,
    action TEXT NOT NULL CHECK (action IN ('user_approved', 'user_rejected', 'user_suspended', 'user_reactivated', 'user_deleted', 'role_changed', 'user_staff_changed', 'reset_code_issued', 'mfa_reset', 'content_deleted', 'content_restored', 'content_purged', 'content_updated', 'sector_created', 'sector_updated', 'sector_deleted', 'report_dismissed', 'report_actioned', 'snapshot_refreshed', 'membership_card_viewed', 'membership_card_verified', 'membership_card_requested', 'content_reverted', 'content_bulk_reverted', 'territory_updated')),
    target_type TEXT NOT NULL CHECK (target_type IN ('user', 'observation', 'nest', 'nest_visit', 'nest_chick', 'photo', 'video', 'field_day', 'sector', 'snapshot', 'territory')),
    target_id TEXT NOT NULL,
    detail TEXT NOT NULL DEFAULT '{}' CHECK (json_valid(detail)),
    at TEXT NOT NULL
);
INSERT INTO admin_events_new SELECT id, actor_id, actor_pseudonym, action, target_type, target_id, detail, at FROM admin_events;
DROP TABLE admin_events;
ALTER TABLE admin_events_new RENAME TO admin_events;
CREATE INDEX admin_events_at ON admin_events (at);
CREATE INDEX admin_events_target ON admin_events (target_type, target_id);


INSERT OR IGNORE INTO server_state (key, value) VALUES ('territory_departements', '["54","55","88"]');
