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
