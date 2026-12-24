ALTER TABLE sectors ADD COLUMN source TEXT;

CREATE TABLE geo_communes (
    code TEXT PRIMARY KEY,
    name TEXT NOT NULL,
    geometry TEXT NOT NULL,
    fetched_at TEXT NOT NULL
);
