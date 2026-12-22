CREATE TABLE videos (
    id TEXT PRIMARY KEY,
    observation_id TEXT REFERENCES observations(id) ON DELETE CASCADE,
    nest_id TEXT REFERENCES nests(id) ON DELETE CASCADE,
    author_id TEXT REFERENCES users(id) ON DELETE SET NULL,
    status TEXT NOT NULL DEFAULT 'uploading' CHECK (status IN ('uploading', 'ready')),
    bytes INTEGER NOT NULL CHECK (bytes > 0 AND bytes <= 16777216),
    received_bytes INTEGER NOT NULL DEFAULT 0 CHECK (received_bytes >= 0 AND received_bytes <= bytes),
    sha256 TEXT NOT NULL CHECK (length(sha256) = 64),
    width INTEGER CHECK (width IS NULL OR width > 0),
    height INTEGER CHECK (height IS NULL OR height > 0),
    rotation INTEGER CHECK (rotation IS NULL OR rotation IN (0, 90, 180, 270)),
    duration_ms INTEGER CHECK (duration_ms IS NULL OR duration_ms BETWEEN 1 AND 30500),
    frame_rate REAL CHECK (frame_rate IS NULL OR (frame_rate > 0 AND frame_rate <= 30.5)),
    codec TEXT,
    poster_width INTEGER NOT NULL CHECK (poster_width > 0),
    poster_height INTEGER NOT NULL CHECK (poster_height > 0),
    poster_bytes INTEGER NOT NULL CHECK (poster_bytes > 0),
    created_at TEXT NOT NULL,
    updated_at TEXT NOT NULL,
    ready_at TEXT,
    deleted_at TEXT,
    CHECK ((observation_id IS NULL) <> (nest_id IS NULL)),
    CHECK (status = 'uploading' OR (received_bytes = bytes AND width IS NOT NULL AND height IS NOT NULL AND rotation IS NOT NULL AND duration_ms IS NOT NULL AND frame_rate IS NOT NULL AND codec IS NOT NULL AND ready_at IS NOT NULL))
);
CREATE INDEX videos_observation ON videos (observation_id);
CREATE INDEX videos_nest ON videos (nest_id);
CREATE INDEX videos_author ON videos (author_id);
CREATE INDEX videos_uploading ON videos (status, updated_at);
