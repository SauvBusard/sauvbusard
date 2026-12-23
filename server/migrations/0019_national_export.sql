ALTER TABLE users ADD COLUMN national_volunteer_id TEXT CHECK (national_volunteer_id IS NULL OR (length(national_volunteer_id) BETWEEN 1 AND 10 AND national_volunteer_id NOT GLOB '*[^0-9]*'));

CREATE TABLE national_templates (
    id TEXT PRIMARY KEY,
    version INTEGER NOT NULL UNIQUE,
    storage_key TEXT NOT NULL,
    filename TEXT NOT NULL,
    bytes INTEGER NOT NULL,
    template_year INTEGER,
    uploaded_by TEXT REFERENCES users(id) ON DELETE SET NULL,
    uploaded_at TEXT NOT NULL
);
