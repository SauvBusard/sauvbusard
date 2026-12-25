CREATE TABLE notification_preferences (
    account_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    kind TEXT NOT NULL CHECK (length(kind) BETWEEN 1 AND 32),
    enabled INTEGER NOT NULL CHECK (enabled IN (0, 1)),
    updated_at TEXT NOT NULL,
    PRIMARY KEY (account_id, kind)
) WITHOUT ROWID;

CREATE TABLE admin_notifications (
    id TEXT PRIMARY KEY,
    author_id TEXT REFERENCES users(id) ON DELETE SET NULL,
    title TEXT NOT NULL CHECK (length(title) BETWEEN 1 AND 60),
    body TEXT NOT NULL CHECK (length(body) BETWEEN 1 AND 300),
    audience TEXT NOT NULL CHECK (audience IN ('all', 'grades')),
    grades TEXT NOT NULL DEFAULT '[]' CHECK (json_valid(grades)),
    status TEXT NOT NULL DEFAULT 'sending' CHECK (status IN ('sending', 'sent', 'interrupted')),
    targeted_accounts INTEGER NOT NULL DEFAULT 0,
    devices_targeted INTEGER NOT NULL DEFAULT 0,
    devices_delivered INTEGER NOT NULL DEFAULT 0,
    devices_failed INTEGER NOT NULL DEFAULT 0,
    created_at TEXT NOT NULL,
    completed_at TEXT
);
CREATE INDEX admin_notifications_created ON admin_notifications (created_at, id);
CREATE INDEX admin_notifications_author ON admin_notifications (author_id, created_at);

CREATE TABLE admin_notification_recipients (
    notification_id TEXT NOT NULL REFERENCES admin_notifications(id) ON DELETE CASCADE,
    account_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    PRIMARY KEY (notification_id, account_id)
) WITHOUT ROWID;
CREATE INDEX admin_notification_recipients_account ON admin_notification_recipients (account_id, notification_id);
