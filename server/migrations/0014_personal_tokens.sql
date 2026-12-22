CREATE TABLE personal_tokens (
    id TEXT PRIMARY KEY,
    account_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    name TEXT NOT NULL CHECK (length(name) BETWEEN 1 AND 60),
    token_hash TEXT NOT NULL UNIQUE,
    created_at TEXT NOT NULL,
    expires_at TEXT NOT NULL,
    last_used_at TEXT,
    revoked_at TEXT
);
CREATE INDEX personal_tokens_account ON personal_tokens (account_id, revoked_at);

CREATE TABLE account_events_new (
    id TEXT PRIMARY KEY,
    user_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    kind TEXT NOT NULL CHECK (kind IN ('registered', 'approved', 'rejected', 'suspended', 'reactivated', 'password_changed', 'password_recovered', 'password_reset_by_admin', 'reset_code_issued', 'recovery_codes_regenerated', 'mfa_enabled', 'mfa_disabled', 'mfa_reset_by_admin', 'role_changed', 'deletion_requested', 'deletion_cancelled', 'content_moderated', 'membership_card_requested', 'token_created', 'token_revoked')),
    actor_id TEXT,
    at TEXT NOT NULL,
    reason TEXT CHECK (reason IS NULL OR reason IN ('inappropriate', 'harassment', 'personal_data', 'false_data', 'spam', 'other')),
    target_type TEXT,
    target_id TEXT,
    membership_card_reason TEXT CHECK (membership_card_reason IS NULL OR membership_card_reason IN ('unreadable', 'invalid', 'expired'))
);
INSERT INTO account_events_new SELECT id, user_id, kind, actor_id, at, reason, target_type, target_id, membership_card_reason FROM account_events;
DROP TABLE account_events;
ALTER TABLE account_events_new RENAME TO account_events;
CREATE INDEX account_events_user ON account_events (user_id, at);
