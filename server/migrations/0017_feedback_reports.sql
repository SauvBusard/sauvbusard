CREATE TABLE feedback_reports (
    id TEXT PRIMARY KEY,
    account_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    issue_number INTEGER NOT NULL,
    issue_url TEXT NOT NULL,
    issue_body TEXT NOT NULL,
    category TEXT NOT NULL CHECK (category IN ('bug', 'idea', 'question')),
    surface TEXT NOT NULL CHECK (surface IN ('app', 'site')),
    created_at TEXT NOT NULL
);
CREATE INDEX feedback_reports_account ON feedback_reports (account_id, created_at);
CREATE INDEX feedback_reports_created ON feedback_reports (created_at);

CREATE TABLE feedback_media (
    id TEXT PRIMARY KEY,
    feedback_id TEXT NOT NULL REFERENCES feedback_reports(id) ON DELETE CASCADE,
    position INTEGER NOT NULL,
    kind TEXT NOT NULL CHECK (kind IN ('screenshot', 'photo', 'video')),
    status TEXT NOT NULL CHECK (status IN ('pending', 'approved', 'rejected', 'expired')),
    storage_key TEXT,
    bytes INTEGER NOT NULL,
    public_url TEXT,
    created_at TEXT NOT NULL,
    decided_at TEXT,
    decided_by TEXT REFERENCES users(id) ON DELETE SET NULL,
    UNIQUE (feedback_id, position)
);
CREATE INDEX feedback_media_status ON feedback_media (status, created_at);
