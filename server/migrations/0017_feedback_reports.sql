CREATE TABLE feedback_reports (
    id TEXT PRIMARY KEY,
    account_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    issue_number INTEGER NOT NULL,
    issue_url TEXT NOT NULL,
    category TEXT NOT NULL CHECK (category IN ('bug', 'idea', 'question')),
    surface TEXT NOT NULL CHECK (surface IN ('app', 'site')),
    created_at TEXT NOT NULL
);
CREATE INDEX feedback_reports_account ON feedback_reports (account_id, created_at);
CREATE INDEX feedback_reports_created ON feedback_reports (created_at);
