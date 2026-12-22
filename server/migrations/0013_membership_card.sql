ALTER TABLE users ADD COLUMN membership_card_state TEXT NOT NULL DEFAULT 'not_required' CHECK (membership_card_state IN ('not_required', 'missing', 'submitted', 'verified', 'requested'));
ALTER TABLE users ADD COLUMN membership_card_key TEXT;
ALTER TABLE users ADD COLUMN membership_card_bytes INTEGER;
ALTER TABLE users ADD COLUMN membership_card_submitted_at TEXT;
ALTER TABLE users ADD COLUMN membership_card_resubmit_reason TEXT CHECK (membership_card_resubmit_reason IS NULL OR membership_card_resubmit_reason IN ('unreadable', 'invalid', 'expired'));
ALTER TABLE users ADD COLUMN membership_card_requested_at TEXT;
ALTER TABLE users ADD COLUMN membership_card_verified_at TEXT;
ALTER TABLE users ADD COLUMN membership_card_verified_by TEXT REFERENCES users(id) ON DELETE SET NULL;

CREATE TABLE account_events_new (
    id TEXT PRIMARY KEY,
    user_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    kind TEXT NOT NULL CHECK (kind IN ('registered', 'approved', 'rejected', 'suspended', 'reactivated', 'password_changed', 'password_recovered', 'password_reset_by_admin', 'reset_code_issued', 'recovery_codes_regenerated', 'mfa_enabled', 'mfa_disabled', 'mfa_reset_by_admin', 'role_changed', 'deletion_requested', 'deletion_cancelled', 'content_moderated', 'membership_card_requested')),
    actor_id TEXT,
    at TEXT NOT NULL,
    reason TEXT CHECK (reason IS NULL OR reason IN ('inappropriate', 'harassment', 'personal_data', 'false_data', 'spam', 'other')),
    target_type TEXT,
    target_id TEXT,
    membership_card_reason TEXT CHECK (membership_card_reason IS NULL OR membership_card_reason IN ('unreadable', 'invalid', 'expired'))
);
INSERT INTO account_events_new (id, user_id, kind, actor_id, at, reason, target_type, target_id) SELECT id, user_id, kind, actor_id, at, reason, target_type, target_id FROM account_events;
DROP TABLE account_events;
ALTER TABLE account_events_new RENAME TO account_events;
CREATE INDEX account_events_user ON account_events (user_id, at);

CREATE TABLE admin_events_new (
    id TEXT PRIMARY KEY,
    actor_id TEXT NOT NULL,
    actor_pseudonym TEXT NOT NULL,
    action TEXT NOT NULL CHECK (action IN ('user_approved', 'user_rejected', 'user_suspended', 'user_reactivated', 'user_deleted', 'role_changed', 'reset_code_issued', 'mfa_reset', 'content_deleted', 'content_restored', 'content_purged', 'sector_created', 'sector_updated', 'sector_deleted', 'report_dismissed', 'report_actioned', 'snapshot_refreshed', 'membership_card_viewed', 'membership_card_verified', 'membership_card_requested')),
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
