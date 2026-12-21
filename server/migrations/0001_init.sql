
CREATE TABLE seq_counter (
    id INTEGER PRIMARY KEY CHECK (id = 1),
    value INTEGER NOT NULL
);
INSERT INTO seq_counter (id, value) VALUES (1, 0);

CREATE TABLE sync_purge (
    id INTEGER PRIMARY KEY CHECK (id = 1),
    purged_through_seq INTEGER NOT NULL
);
INSERT INTO sync_purge (id, purged_through_seq) VALUES (1, 0);

CREATE TABLE users (
    id TEXT PRIMARY KEY,
    email TEXT NOT NULL COLLATE NOCASE UNIQUE,
    pseudonym TEXT NOT NULL COLLATE NOCASE UNIQUE CHECK (length(pseudonym) BETWEEN 3 AND 32),
    display_name TEXT CHECK (display_name IS NULL OR length(display_name) <= 64),
    password_hash TEXT NOT NULL,
    role TEXT NOT NULL DEFAULT 'observer' CHECK (role IN ('observer', 'coordinator', 'admin')),
    locale TEXT NOT NULL DEFAULT 'fr',
    created_at TEXT NOT NULL,
    updated_at TEXT NOT NULL,
    last_seen_at TEXT NOT NULL
);

CREATE TABLE consents (
    id TEXT PRIMARY KEY,
    user_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    privacy_policy_version TEXT NOT NULL,
    accepted_at TEXT NOT NULL,
    UNIQUE (user_id, privacy_policy_version)
);

CREATE TABLE refresh_tokens (
    token_hash TEXT PRIMARY KEY,
    user_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    family_id TEXT NOT NULL,
    issued_at TEXT NOT NULL,
    expires_at TEXT NOT NULL,
    revoked_at TEXT
);
CREATE INDEX refresh_tokens_family ON refresh_tokens (family_id);
CREATE INDEX refresh_tokens_user ON refresh_tokens (user_id);

CREATE TABLE sectors (
    id TEXT PRIMARY KEY,
    name TEXT NOT NULL,
    geometry TEXT NOT NULL,
    min_lon REAL NOT NULL,
    min_lat REAL NOT NULL,
    max_lon REAL NOT NULL,
    max_lat REAL NOT NULL,
    created_at TEXT NOT NULL,
    updated_at TEXT NOT NULL
);

CREATE TABLE sector_coordinators (
    sector_id TEXT NOT NULL REFERENCES sectors(id) ON DELETE CASCADE,
    user_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    PRIMARY KEY (sector_id, user_id)
);
CREATE INDEX sector_coordinators_user ON sector_coordinators (user_id);

CREATE TABLE nests (
    id TEXT PRIMARY KEY,
    author_id TEXT REFERENCES users(id) ON DELETE SET NULL,
    seq INTEGER NOT NULL,
    species TEXT NOT NULL DEFAULT 'unknown' CHECK (species IN ('pygargus', 'cyaneus', 'aeruginosus', 'macrourus', 'maillardi', 'unknown')),
    season_year INTEGER NOT NULL CHECK (season_year BETWEEN 1990 AND 2100),
    sheet_type TEXT NOT NULL DEFAULT 'NID' CHECK (sheet_type IN ('NID', 'CPL')),
    nest_type TEXT NOT NULL DEFAULT 'birth' CHECK (nest_type IN ('birth', 'host', 'care_center', 'hack', 'release_site')),
    status TEXT NOT NULL DEFAULT 'suspected' CHECK (status IN ('suspected', 'located', 'marked', 'protected', 'fledged', 'fledged_cleared', 'failed_protected', 'failed')),
    local_code TEXT,
    national_code TEXT UNIQUE,
    lat REAL NOT NULL CHECK (lat BETWEEN -90 AND 90),
    lon REAL NOT NULL CHECK (lon BETWEEN -180 AND 180),
    region_code TEXT,
    departement_code TEXT,
    commune_insee TEXT CHECK (commune_insee IS NULL OR length(commune_insee) = 5),
    lieu_dit TEXT,
    sector_id TEXT REFERENCES sectors(id) ON DELETE SET NULL,
    pair_found_on TEXT,
    nest_found_on TEXT,
    first_visit_on TEXT,
    laying_estimated_on TEXT,
    fledging_on TEXT,
    harvest_on TEXT,
    harvest_precision TEXT NOT NULL DEFAULT 'exact' CHECK (harvest_precision IN ('exact', 'before', 'after')),
    brood_stage_first_visit TEXT,
    drone_used INTEGER NOT NULL DEFAULT 0 CHECK (drone_used IN (0, 1)),
    drone_flights INTEGER NOT NULL DEFAULT 0 CHECK (drone_flights >= 0),
    eggs_count INTEGER CHECK (eggs_count IS NULL OR eggs_count >= 0),
    laying_code TEXT CHECK (laying_code IS NULL OR laying_code IN ('OBS', 'DED')),
    eggs_unhatched INTEGER CHECK (eggs_unhatched IS NULL OR eggs_unhatched >= 0),
    chicks_max INTEGER CHECK (chicks_max IS NULL OR chicks_max >= 0),
    chicks_dead_in_nest INTEGER CHECK (chicks_dead_in_nest IS NULL OR chicks_dead_in_nest >= 0),
    chicks_missing INTEGER CHECK (chicks_missing IS NULL OR chicks_missing >= 0),
    chicks_ringed INTEGER CHECK (chicks_ringed IS NULL OR chicks_ringed >= 0),
    fledged_before_harvest INTEGER CHECK (fledged_before_harvest IS NULL OR fledged_before_harvest >= 0),
    fledged_after_harvest INTEGER CHECK (fledged_after_harvest IS NULL OR fledged_after_harvest >= 0),
    fledged_ringed INTEGER CHECK (fledged_ringed IS NULL OR fledged_ringed >= 0),
    dead_after_fledging INTEGER CHECK (dead_after_fledging IS NULL OR dead_after_fledging >= 0),
    failure_cause TEXT,
    habitat TEXT CHECK (habitat IS NULL OR habitat IN ('AVO', 'BAB', 'BLE', 'BLB', 'CIV', 'COL', 'CF', 'DAC', 'FET', 'FRI', 'PRA', 'JAC', 'LAH', 'LAS', 'LUZ', 'MAR', 'ORP', 'ORH', 'PIN', 'POI', 'RAY', 'FEU', 'RON', 'ROS', 'AUT')),
    protection_method TEXT NOT NULL DEFAULT 'NON' CHECK (protection_method IN ('NON', 'CGT', 'CAG', 'SA', 'DEG', 'DEP', 'JAL', 'BOT', 'CEL', 'INJ', 'NTM', 'CDS', 'CANM', 'AUT')),
    stakes INTEGER NOT NULL DEFAULT 0 CHECK (stakes IN (0, 1)),
    protection_installed_on TEXT,
    protection_removed_on TEXT,
    protection_moves TEXT NOT NULL DEFAULT '[]' CHECK (json_valid(protection_moves) AND json_array_length(protection_moves) <= 6),
    male_identity TEXT NOT NULL DEFAULT 'unknown' CHECK (male_identity IN ('ringed', 'not_ringed', 'tagged_read', 'tagged_unread', 'not_tagged', 'unknown')),
    male_tag_code TEXT,
    male_ring TEXT,
    male_melanistic INTEGER NOT NULL DEFAULT 0 CHECK (male_melanistic IN (0, 1)),
    female_identity TEXT NOT NULL DEFAULT 'unknown' CHECK (female_identity IN ('ringed', 'not_ringed', 'tagged_read', 'tagged_unread', 'not_tagged', 'unknown')),
    female_tag_code TEXT,
    female_ring TEXT,
    female_melanistic INTEGER NOT NULL DEFAULT 0 CHECK (female_melanistic IN (0, 1)),
    farmer_agreement TEXT NOT NULL DEFAULT 'pending' CHECK (farmer_agreement IN ('yes', 'no', 'pending')),
    farmer_contacted_on TEXT,
    remarks TEXT,
    created_at TEXT NOT NULL,
    updated_at TEXT NOT NULL,
    deleted_at TEXT
);
CREATE INDEX nests_seq ON nests (seq);
CREATE INDEX nests_author_seq ON nests (author_id, seq);
CREATE INDEX nests_geo ON nests (lat, lon);
CREATE INDEX nests_year_species ON nests (season_year, species);
CREATE INDEX nests_sector ON nests (sector_id);
CREATE INDEX nests_dep ON nests (departement_code);

CREATE TABLE nest_farmer_contacts (
    nest_id TEXT PRIMARY KEY REFERENCES nests(id) ON DELETE CASCADE,
    contact TEXT NOT NULL,
    updated_at TEXT NOT NULL
);

CREATE TABLE nest_status_events (
    id TEXT PRIMARY KEY,
    nest_id TEXT NOT NULL REFERENCES nests(id) ON DELETE CASCADE,
    from_status TEXT,
    to_status TEXT NOT NULL,
    changed_at TEXT NOT NULL,
    actor_id TEXT REFERENCES users(id) ON DELETE SET NULL,
    note TEXT
);
CREATE INDEX nest_status_events_nest ON nest_status_events (nest_id, changed_at);

CREATE TABLE nest_visits (
    id TEXT PRIMARY KEY,
    nest_id TEXT NOT NULL REFERENCES nests(id) ON DELETE CASCADE,
    author_id TEXT REFERENCES users(id) ON DELETE SET NULL,
    seq INTEGER NOT NULL,
    visited_at TEXT NOT NULL,
    eggs_seen INTEGER CHECK (eggs_seen IS NULL OR eggs_seen >= 0),
    chicks_seen INTEGER CHECK (chicks_seen IS NULL OR chicks_seen >= 0),
    notes TEXT,
    created_at TEXT NOT NULL,
    updated_at TEXT NOT NULL,
    deleted_at TEXT
);
CREATE INDEX nest_visits_nest ON nest_visits (nest_id);
CREATE INDEX nest_visits_seq ON nest_visits (seq);
CREATE INDEX nest_visits_author_seq ON nest_visits (author_id, seq);

CREATE TABLE nest_chicks (
    id TEXT PRIMARY KEY,
    nest_id TEXT NOT NULL REFERENCES nests(id) ON DELETE CASCADE,
    author_id TEXT REFERENCES users(id) ON DELETE SET NULL,
    seq INTEGER NOT NULL,
    ring_number TEXT,
    weight_g INTEGER CHECK (weight_g IS NULL OR weight_g > 0),
    sex TEXT NOT NULL DEFAULT '?' CHECK (sex IN ('?', 'female', 'female_probable', 'male', 'male_probable')),
    wing_mm INTEGER CHECK (wing_mm IS NULL OR wing_mm > 0),
    ringed_on TEXT,
    age_days INTEGER,
    birth_on TEXT,
    created_at TEXT NOT NULL,
    updated_at TEXT NOT NULL,
    deleted_at TEXT
);
CREATE INDEX nest_chicks_nest ON nest_chicks (nest_id);
CREATE INDEX nest_chicks_seq ON nest_chicks (seq);
CREATE INDEX nest_chicks_author_seq ON nest_chicks (author_id, seq);

CREATE TABLE observations (
    id TEXT PRIMARY KEY,
    author_id TEXT REFERENCES users(id) ON DELETE SET NULL,
    seq INTEGER NOT NULL,
    observed_at TEXT NOT NULL,
    lat REAL NOT NULL CHECK (lat BETWEEN -90 AND 90),
    lon REAL NOT NULL CHECK (lon BETWEEN -180 AND 180),
    location_source TEXT NOT NULL DEFAULT 'gps' CHECK (location_source IN ('gps', 'map')),
    gps_accuracy_m REAL CHECK (gps_accuracy_m IS NULL OR gps_accuracy_m >= 0),
    species TEXT NOT NULL DEFAULT 'unknown' CHECK (species IN ('pygargus', 'cyaneus', 'aeruginosus', 'macrourus', 'maillardi', 'unknown')),
    sex TEXT NOT NULL DEFAULT 'unknown' CHECK (sex IN ('male', 'female', 'pair', 'immature', 'female_type', 'unknown')),
    breeding_index INTEGER NOT NULL DEFAULT 1 CHECK (breeding_index BETWEEN 0 AND 9),
    tag_status TEXT NOT NULL DEFAULT 'undefined' CHECK (tag_status IN ('no', 'unread', 'read', 'undefined')),
    wing_tag_code TEXT,
    ring_number TEXT,
    melanistic INTEGER NOT NULL DEFAULT 0 CHECK (melanistic IN (0, 1)),
    count INTEGER NOT NULL DEFAULT 1 CHECK (count >= 1),
    notes TEXT NOT NULL DEFAULT '' CHECK (length(notes) <= 2000),
    nest_id TEXT REFERENCES nests(id) ON DELETE SET NULL,
    region_code TEXT,
    departement_code TEXT,
    sector_id TEXT REFERENCES sectors(id) ON DELETE SET NULL,
    created_at TEXT NOT NULL,
    updated_at TEXT NOT NULL,
    deleted_at TEXT
);
CREATE INDEX observations_seq ON observations (seq);
CREATE INDEX observations_author_seq ON observations (author_id, seq);
CREATE INDEX observations_geo ON observations (lat, lon);
CREATE INDEX observations_observed_at ON observations (observed_at);
CREATE INDEX observations_species ON observations (species);
CREATE INDEX observations_sector ON observations (sector_id);
CREATE INDEX observations_dep ON observations (departement_code);

CREATE TABLE photos (
    id TEXT PRIMARY KEY,
    observation_id TEXT REFERENCES observations(id) ON DELETE CASCADE,
    nest_id TEXT REFERENCES nests(id) ON DELETE CASCADE,
    author_id TEXT REFERENCES users(id) ON DELETE SET NULL,
    width INTEGER NOT NULL,
    height INTEGER NOT NULL,
    bytes INTEGER NOT NULL,
    created_at TEXT NOT NULL,
    CHECK ((observation_id IS NULL) <> (nest_id IS NULL))
);
CREATE INDEX photos_observation ON photos (observation_id);
CREATE INDEX photos_nest ON photos (nest_id);

CREATE TABLE votes (
    observation_id TEXT NOT NULL REFERENCES observations(id) ON DELETE CASCADE,
    voter_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    value INTEGER NOT NULL CHECK (value IN (-1, 1)),
    created_at TEXT NOT NULL,
    updated_at TEXT NOT NULL,
    PRIMARY KEY (observation_id, voter_id)
);
CREATE INDEX votes_voter ON votes (voter_id, created_at);

CREATE TABLE endorsements (
    user_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    endorser_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    created_at TEXT NOT NULL,
    PRIMARY KEY (user_id, endorser_id),
    CHECK (user_id <> endorser_id)
);
CREATE INDEX endorsements_endorser ON endorsements (endorser_id, created_at);

CREATE TABLE access_audit (
    actor_id TEXT NOT NULL,
    actor_pseudonym TEXT NOT NULL,
    entity_type TEXT NOT NULL CHECK (entity_type IN ('observation', 'nest', 'export')),
    entity_id TEXT NOT NULL,
    day TEXT NOT NULL,
    first_at TEXT NOT NULL,
    PRIMARY KEY (actor_id, entity_type, entity_id, day)
);
CREATE INDEX access_audit_day ON access_audit (day);
