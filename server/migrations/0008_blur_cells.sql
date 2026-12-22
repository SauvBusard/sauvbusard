ALTER TABLE observations ADD COLUMN blur_lat REAL;
ALTER TABLE observations ADD COLUMN blur_lon REAL;
ALTER TABLE nests ADD COLUMN blur_lat REAL;
ALTER TABLE nests ADD COLUMN blur_lon REAL;
CREATE TABLE blur_state (
    id INTEGER PRIMARY KEY CHECK (id = 1),
    grid_m REAL NOT NULL
);
