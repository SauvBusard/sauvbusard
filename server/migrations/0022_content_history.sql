CREATE TABLE content_versions (
    id INTEGER PRIMARY KEY,
    entity_type TEXT NOT NULL CHECK (entity_type IN ('observation', 'nest', 'nest_visit', 'nest_chick', 'photo', 'video', 'field_day')),
    entity_id TEXT NOT NULL,
    version INTEGER NOT NULL CHECK (version >= 1),
    kind TEXT NOT NULL CHECK (kind IN ('initial', 'create', 'update', 'trash', 'restore', 'revert')),
    snapshot TEXT NOT NULL CHECK (json_valid(snapshot)),
    actor_id TEXT,
    actor_role TEXT,
    via TEXT NOT NULL CHECK (via IN ('app', 'web', 'token', 'admin', 'system')),
    reason TEXT CHECK (reason IS NULL OR length(reason) <= 500),
    reverted_to INTEGER,
    batch_id TEXT,
    created_at TEXT NOT NULL,
    UNIQUE (entity_type, entity_id, version)
);
CREATE INDEX content_versions_created ON content_versions (created_at);
CREATE INDEX content_versions_actor ON content_versions (actor_id, created_at);
CREATE INDEX content_versions_batch ON content_versions (batch_id);

CREATE TABLE change_context (
    id INTEGER PRIMARY KEY CHECK (id = 1),
    actor_id TEXT,
    actor_role TEXT,
    via TEXT NOT NULL CHECK (via IN ('app', 'web', 'token', 'admin', 'system')),
    reason TEXT,
    entity_type TEXT,
    entity_id TEXT,
    kind TEXT,
    reverted_to INTEGER,
    batch_id TEXT,
    at TEXT NOT NULL
);

INSERT INTO content_versions (entity_type, entity_id, version, kind, snapshot, actor_id, actor_role, via, created_at)
SELECT 'observation', id, 1, 'initial', json_object('id', observations.id, 'author_id', observations.author_id, 'observed_at', observations.observed_at, 'lat', observations.lat, 'lon', observations.lon, 'location_source', observations.location_source, 'gps_accuracy_m', observations.gps_accuracy_m, 'species', observations.species, 'sex', observations.sex, 'breeding_index', observations.breeding_index, 'tag_status', observations.tag_status, 'wing_tag_code', observations.wing_tag_code, 'ring_number', observations.ring_number, 'melanistic', observations.melanistic, 'count', observations.count, 'notes', observations.notes, 'nest_id', observations.nest_id, 'region_code', observations.region_code, 'departement_code', observations.departement_code, 'sector_id', observations.sector_id, 'created_at', observations.created_at, 'updated_at', observations.updated_at, 'deleted_at', observations.deleted_at), NULL, NULL, 'system', COALESCE(updated_at, created_at) FROM observations;

INSERT INTO content_versions (entity_type, entity_id, version, kind, snapshot, actor_id, actor_role, via, created_at)
SELECT 'nest', id, 1, 'initial', json_object('id', nests.id, 'author_id', nests.author_id, 'species', nests.species, 'season_year', nests.season_year, 'sheet_type', nests.sheet_type, 'nest_type', nests.nest_type, 'status', nests.status, 'local_code', nests.local_code, 'national_code', nests.national_code, 'lat', nests.lat, 'lon', nests.lon, 'region_code', nests.region_code, 'departement_code', nests.departement_code, 'commune_insee', nests.commune_insee, 'lieu_dit', nests.lieu_dit, 'sector_id', nests.sector_id, 'pair_found_on', nests.pair_found_on, 'nest_found_on', nests.nest_found_on, 'first_visit_on', nests.first_visit_on, 'laying_estimated_on', nests.laying_estimated_on, 'fledging_on', nests.fledging_on, 'harvest_on', nests.harvest_on, 'harvest_precision', nests.harvest_precision, 'brood_stage_first_visit', nests.brood_stage_first_visit, 'drone_used', nests.drone_used, 'drone_flights', nests.drone_flights, 'eggs_count', nests.eggs_count, 'laying_code', nests.laying_code, 'eggs_unhatched', nests.eggs_unhatched, 'chicks_max', nests.chicks_max, 'chicks_dead_in_nest', nests.chicks_dead_in_nest, 'chicks_missing', nests.chicks_missing, 'chicks_ringed', nests.chicks_ringed, 'fledged_before_harvest', nests.fledged_before_harvest, 'fledged_after_harvest', nests.fledged_after_harvest, 'fledged_ringed', nests.fledged_ringed, 'dead_after_fledging', nests.dead_after_fledging, 'failure_cause', nests.failure_cause, 'habitat', nests.habitat, 'protection_method', nests.protection_method, 'stakes', nests.stakes, 'protection_installed_on', nests.protection_installed_on, 'protection_removed_on', nests.protection_removed_on, 'protection_moves', json(nests.protection_moves), 'male_identity', nests.male_identity, 'male_tag_code', nests.male_tag_code, 'male_ring', nests.male_ring, 'male_melanistic', nests.male_melanistic, 'female_identity', nests.female_identity, 'female_tag_code', nests.female_tag_code, 'female_ring', nests.female_ring, 'female_melanistic', nests.female_melanistic, 'farmer_agreement', nests.farmer_agreement, 'farmer_contacted_on', nests.farmer_contacted_on, 'remarks', nests.remarks, 'created_at', nests.created_at, 'updated_at', nests.updated_at, 'deleted_at', nests.deleted_at), NULL, NULL, 'system', COALESCE(updated_at, created_at) FROM nests;

INSERT INTO content_versions (entity_type, entity_id, version, kind, snapshot, actor_id, actor_role, via, created_at)
SELECT 'nest_visit', id, 1, 'initial', json_object('id', nest_visits.id, 'nest_id', nest_visits.nest_id, 'author_id', nest_visits.author_id, 'visited_at', nest_visits.visited_at, 'eggs_seen', nest_visits.eggs_seen, 'chicks_seen', nest_visits.chicks_seen, 'notes', nest_visits.notes, 'created_at', nest_visits.created_at, 'updated_at', nest_visits.updated_at, 'deleted_at', nest_visits.deleted_at), NULL, NULL, 'system', COALESCE(updated_at, created_at) FROM nest_visits;

INSERT INTO content_versions (entity_type, entity_id, version, kind, snapshot, actor_id, actor_role, via, created_at)
SELECT 'nest_chick', id, 1, 'initial', json_object('id', nest_chicks.id, 'nest_id', nest_chicks.nest_id, 'author_id', nest_chicks.author_id, 'ring_number', nest_chicks.ring_number, 'weight_g', nest_chicks.weight_g, 'sex', nest_chicks.sex, 'wing_mm', nest_chicks.wing_mm, 'ringed_on', nest_chicks.ringed_on, 'age_days', nest_chicks.age_days, 'birth_on', nest_chicks.birth_on, 'created_at', nest_chicks.created_at, 'updated_at', nest_chicks.updated_at, 'deleted_at', nest_chicks.deleted_at), NULL, NULL, 'system', COALESCE(updated_at, created_at) FROM nest_chicks;

INSERT INTO content_versions (entity_type, entity_id, version, kind, snapshot, actor_id, actor_role, via, created_at)
SELECT 'photo', id, 1, 'initial', json_object('id', photos.id, 'observation_id', photos.observation_id, 'nest_id', photos.nest_id, 'author_id', photos.author_id, 'width', photos.width, 'height', photos.height, 'bytes', photos.bytes, 'created_at', photos.created_at, 'deleted_at', photos.deleted_at), NULL, NULL, 'system', COALESCE(created_at, created_at) FROM photos;

INSERT INTO content_versions (entity_type, entity_id, version, kind, snapshot, actor_id, actor_role, via, created_at)
SELECT 'field_day', id, 1, 'initial', json_object('id', field_days.id, 'author_id', field_days.author_id, 'day', field_days.day, 'km', field_days.km, 'duration_min', field_days.duration_min, 'mode', field_days.mode, 'sector_id', field_days.sector_id, 'notes', field_days.notes, 'staff', field_days.staff, 'created_at', field_days.created_at, 'updated_at', field_days.updated_at, 'deleted_at', field_days.deleted_at), NULL, NULL, 'system', COALESCE(updated_at, created_at) FROM field_days;

INSERT INTO content_versions (entity_type, entity_id, version, kind, snapshot, actor_id, actor_role, via, created_at)
SELECT 'video', id, 1, 'initial', json_object('id', videos.id, 'observation_id', videos.observation_id, 'nest_id', videos.nest_id, 'author_id', videos.author_id, 'status', videos.status, 'bytes', videos.bytes, 'sha256', videos.sha256, 'width', videos.width, 'height', videos.height, 'rotation', videos.rotation, 'duration_ms', videos.duration_ms, 'frame_rate', videos.frame_rate, 'codec', videos.codec, 'poster_width', videos.poster_width, 'poster_height', videos.poster_height, 'poster_bytes', videos.poster_bytes, 'created_at', videos.created_at, 'updated_at', videos.updated_at, 'ready_at', videos.ready_at, 'deleted_at', videos.deleted_at), NULL, NULL, 'system', COALESCE(updated_at, created_at) FROM videos WHERE status = 'ready';

CREATE TRIGGER observations_version_insert AFTER INSERT ON observations
BEGIN
    INSERT INTO content_versions (entity_type, entity_id, version, kind, snapshot, actor_id, actor_role, via, reason, reverted_to, batch_id, created_at)
    SELECT 'observation', NEW.id, COALESCE((SELECT MAX(version) FROM content_versions WHERE entity_type = 'observation' AND entity_id = NEW.id), 0) + 1,
        CASE WHEN c.entity_type = 'observation' AND c.entity_id = NEW.id AND c.kind IS NOT NULL THEN c.kind ELSE 'create' END,
        json_object('id', NEW.id, 'author_id', NEW.author_id, 'observed_at', NEW.observed_at, 'lat', NEW.lat, 'lon', NEW.lon, 'location_source', NEW.location_source, 'gps_accuracy_m', NEW.gps_accuracy_m, 'species', NEW.species, 'sex', NEW.sex, 'breeding_index', NEW.breeding_index, 'tag_status', NEW.tag_status, 'wing_tag_code', NEW.wing_tag_code, 'ring_number', NEW.ring_number, 'melanistic', NEW.melanistic, 'count', NEW.count, 'notes', NEW.notes, 'nest_id', NEW.nest_id, 'region_code', NEW.region_code, 'departement_code', NEW.departement_code, 'sector_id', NEW.sector_id, 'created_at', NEW.created_at, 'updated_at', NEW.updated_at, 'deleted_at', NEW.deleted_at),
        COALESCE(c.actor_id, NEW.updated_by, NEW.author_id),
        COALESCE(c.actor_role, (SELECT role FROM users WHERE id = COALESCE(c.actor_id, NEW.updated_by, NEW.author_id))),
        COALESCE(c.via, 'system'),
        c.reason,
        CASE WHEN c.entity_type = 'observation' AND c.entity_id = NEW.id THEN c.reverted_to END,
        c.batch_id,
        COALESCE(c.at, strftime('%Y-%m-%dT%H:%M:%fZ', 'now'))
    FROM (SELECT 1) LEFT JOIN change_context c ON c.id = 1;
END;

CREATE TRIGGER observations_version_update AFTER UPDATE ON observations
WHEN OLD.observed_at IS NOT NEW.observed_at OR OLD.lat IS NOT NEW.lat OR OLD.lon IS NOT NEW.lon OR OLD.location_source IS NOT NEW.location_source OR OLD.gps_accuracy_m IS NOT NEW.gps_accuracy_m OR OLD.species IS NOT NEW.species OR OLD.sex IS NOT NEW.sex OR OLD.breeding_index IS NOT NEW.breeding_index OR OLD.tag_status IS NOT NEW.tag_status OR OLD.wing_tag_code IS NOT NEW.wing_tag_code OR OLD.ring_number IS NOT NEW.ring_number OR OLD.melanistic IS NOT NEW.melanistic OR OLD.count IS NOT NEW.count OR OLD.notes IS NOT NEW.notes OR OLD.nest_id IS NOT NEW.nest_id OR OLD.deleted_at IS NOT NEW.deleted_at
BEGIN

    INSERT INTO content_versions (entity_type, entity_id, version, kind, snapshot, actor_id, actor_role, via, reason, reverted_to, batch_id, created_at)
    SELECT 'observation', NEW.id, COALESCE((SELECT MAX(version) FROM content_versions WHERE entity_type = 'observation' AND entity_id = NEW.id), 0) + 1,
        CASE WHEN c.entity_type = 'observation' AND c.entity_id = NEW.id AND c.kind IS NOT NULL THEN c.kind WHEN OLD.deleted_at IS NULL AND NEW.deleted_at IS NOT NULL THEN 'trash' WHEN OLD.deleted_at IS NOT NULL AND NEW.deleted_at IS NULL THEN 'restore' ELSE 'update' END,
        json_object('id', NEW.id, 'author_id', NEW.author_id, 'observed_at', NEW.observed_at, 'lat', NEW.lat, 'lon', NEW.lon, 'location_source', NEW.location_source, 'gps_accuracy_m', NEW.gps_accuracy_m, 'species', NEW.species, 'sex', NEW.sex, 'breeding_index', NEW.breeding_index, 'tag_status', NEW.tag_status, 'wing_tag_code', NEW.wing_tag_code, 'ring_number', NEW.ring_number, 'melanistic', NEW.melanistic, 'count', NEW.count, 'notes', NEW.notes, 'nest_id', NEW.nest_id, 'region_code', NEW.region_code, 'departement_code', NEW.departement_code, 'sector_id', NEW.sector_id, 'created_at', NEW.created_at, 'updated_at', NEW.updated_at, 'deleted_at', NEW.deleted_at),
        COALESCE(c.actor_id, NEW.updated_by),
        COALESCE(c.actor_role, (SELECT role FROM users WHERE id = COALESCE(c.actor_id, NEW.updated_by))),
        COALESCE(c.via, 'system'),
        c.reason,
        CASE WHEN c.entity_type = 'observation' AND c.entity_id = NEW.id THEN c.reverted_to END,
        c.batch_id,
        COALESCE(c.at, strftime('%Y-%m-%dT%H:%M:%fZ', 'now'))
    FROM (SELECT 1) LEFT JOIN change_context c ON c.id = 1;
END;

CREATE TRIGGER observations_version_purge AFTER DELETE ON observations
BEGIN
    DELETE FROM content_versions WHERE entity_type = 'observation' AND entity_id = OLD.id;
END;

CREATE TRIGGER nests_version_insert AFTER INSERT ON nests
BEGIN
    INSERT INTO content_versions (entity_type, entity_id, version, kind, snapshot, actor_id, actor_role, via, reason, reverted_to, batch_id, created_at)
    SELECT 'nest', NEW.id, COALESCE((SELECT MAX(version) FROM content_versions WHERE entity_type = 'nest' AND entity_id = NEW.id), 0) + 1,
        CASE WHEN c.entity_type = 'nest' AND c.entity_id = NEW.id AND c.kind IS NOT NULL THEN c.kind ELSE 'create' END,
        json_object('id', NEW.id, 'author_id', NEW.author_id, 'species', NEW.species, 'season_year', NEW.season_year, 'sheet_type', NEW.sheet_type, 'nest_type', NEW.nest_type, 'status', NEW.status, 'local_code', NEW.local_code, 'national_code', NEW.national_code, 'lat', NEW.lat, 'lon', NEW.lon, 'region_code', NEW.region_code, 'departement_code', NEW.departement_code, 'commune_insee', NEW.commune_insee, 'lieu_dit', NEW.lieu_dit, 'sector_id', NEW.sector_id, 'pair_found_on', NEW.pair_found_on, 'nest_found_on', NEW.nest_found_on, 'first_visit_on', NEW.first_visit_on, 'laying_estimated_on', NEW.laying_estimated_on, 'fledging_on', NEW.fledging_on, 'harvest_on', NEW.harvest_on, 'harvest_precision', NEW.harvest_precision, 'brood_stage_first_visit', NEW.brood_stage_first_visit, 'drone_used', NEW.drone_used, 'drone_flights', NEW.drone_flights, 'eggs_count', NEW.eggs_count, 'laying_code', NEW.laying_code, 'eggs_unhatched', NEW.eggs_unhatched, 'chicks_max', NEW.chicks_max, 'chicks_dead_in_nest', NEW.chicks_dead_in_nest, 'chicks_missing', NEW.chicks_missing, 'chicks_ringed', NEW.chicks_ringed, 'fledged_before_harvest', NEW.fledged_before_harvest, 'fledged_after_harvest', NEW.fledged_after_harvest, 'fledged_ringed', NEW.fledged_ringed, 'dead_after_fledging', NEW.dead_after_fledging, 'failure_cause', NEW.failure_cause, 'habitat', NEW.habitat, 'protection_method', NEW.protection_method, 'stakes', NEW.stakes, 'protection_installed_on', NEW.protection_installed_on, 'protection_removed_on', NEW.protection_removed_on, 'protection_moves', json(NEW.protection_moves), 'male_identity', NEW.male_identity, 'male_tag_code', NEW.male_tag_code, 'male_ring', NEW.male_ring, 'male_melanistic', NEW.male_melanistic, 'female_identity', NEW.female_identity, 'female_tag_code', NEW.female_tag_code, 'female_ring', NEW.female_ring, 'female_melanistic', NEW.female_melanistic, 'farmer_agreement', NEW.farmer_agreement, 'farmer_contacted_on', NEW.farmer_contacted_on, 'remarks', NEW.remarks, 'created_at', NEW.created_at, 'updated_at', NEW.updated_at, 'deleted_at', NEW.deleted_at),
        COALESCE(c.actor_id, NEW.updated_by, NEW.author_id),
        COALESCE(c.actor_role, (SELECT role FROM users WHERE id = COALESCE(c.actor_id, NEW.updated_by, NEW.author_id))),
        COALESCE(c.via, 'system'),
        c.reason,
        CASE WHEN c.entity_type = 'nest' AND c.entity_id = NEW.id THEN c.reverted_to END,
        c.batch_id,
        COALESCE(c.at, strftime('%Y-%m-%dT%H:%M:%fZ', 'now'))
    FROM (SELECT 1) LEFT JOIN change_context c ON c.id = 1;
END;

CREATE TRIGGER nests_version_update AFTER UPDATE ON nests
WHEN OLD.species IS NOT NEW.species OR OLD.season_year IS NOT NEW.season_year OR OLD.sheet_type IS NOT NEW.sheet_type OR OLD.nest_type IS NOT NEW.nest_type OR OLD.status IS NOT NEW.status OR OLD.local_code IS NOT NEW.local_code OR OLD.national_code IS NOT NEW.national_code OR OLD.lat IS NOT NEW.lat OR OLD.lon IS NOT NEW.lon OR OLD.commune_insee IS NOT NEW.commune_insee OR OLD.lieu_dit IS NOT NEW.lieu_dit OR OLD.pair_found_on IS NOT NEW.pair_found_on OR OLD.nest_found_on IS NOT NEW.nest_found_on OR OLD.first_visit_on IS NOT NEW.first_visit_on OR OLD.laying_estimated_on IS NOT NEW.laying_estimated_on OR OLD.fledging_on IS NOT NEW.fledging_on OR OLD.harvest_on IS NOT NEW.harvest_on OR OLD.harvest_precision IS NOT NEW.harvest_precision OR OLD.brood_stage_first_visit IS NOT NEW.brood_stage_first_visit OR OLD.drone_used IS NOT NEW.drone_used OR OLD.drone_flights IS NOT NEW.drone_flights OR OLD.eggs_count IS NOT NEW.eggs_count OR OLD.laying_code IS NOT NEW.laying_code OR OLD.eggs_unhatched IS NOT NEW.eggs_unhatched OR OLD.chicks_max IS NOT NEW.chicks_max OR OLD.chicks_dead_in_nest IS NOT NEW.chicks_dead_in_nest OR OLD.chicks_missing IS NOT NEW.chicks_missing OR OLD.chicks_ringed IS NOT NEW.chicks_ringed OR OLD.fledged_before_harvest IS NOT NEW.fledged_before_harvest OR OLD.fledged_after_harvest IS NOT NEW.fledged_after_harvest OR OLD.fledged_ringed IS NOT NEW.fledged_ringed OR OLD.dead_after_fledging IS NOT NEW.dead_after_fledging OR OLD.failure_cause IS NOT NEW.failure_cause OR OLD.habitat IS NOT NEW.habitat OR OLD.protection_method IS NOT NEW.protection_method OR OLD.stakes IS NOT NEW.stakes OR OLD.protection_installed_on IS NOT NEW.protection_installed_on OR OLD.protection_removed_on IS NOT NEW.protection_removed_on OR OLD.protection_moves IS NOT NEW.protection_moves OR OLD.male_identity IS NOT NEW.male_identity OR OLD.male_tag_code IS NOT NEW.male_tag_code OR OLD.male_ring IS NOT NEW.male_ring OR OLD.male_melanistic IS NOT NEW.male_melanistic OR OLD.female_identity IS NOT NEW.female_identity OR OLD.female_tag_code IS NOT NEW.female_tag_code OR OLD.female_ring IS NOT NEW.female_ring OR OLD.female_melanistic IS NOT NEW.female_melanistic OR OLD.farmer_agreement IS NOT NEW.farmer_agreement OR OLD.farmer_contacted_on IS NOT NEW.farmer_contacted_on OR OLD.remarks IS NOT NEW.remarks OR OLD.deleted_at IS NOT NEW.deleted_at
BEGIN

    INSERT INTO content_versions (entity_type, entity_id, version, kind, snapshot, actor_id, actor_role, via, reason, reverted_to, batch_id, created_at)
    SELECT 'nest', NEW.id, COALESCE((SELECT MAX(version) FROM content_versions WHERE entity_type = 'nest' AND entity_id = NEW.id), 0) + 1,
        CASE WHEN c.entity_type = 'nest' AND c.entity_id = NEW.id AND c.kind IS NOT NULL THEN c.kind WHEN OLD.deleted_at IS NULL AND NEW.deleted_at IS NOT NULL THEN 'trash' WHEN OLD.deleted_at IS NOT NULL AND NEW.deleted_at IS NULL THEN 'restore' ELSE 'update' END,
        json_object('id', NEW.id, 'author_id', NEW.author_id, 'species', NEW.species, 'season_year', NEW.season_year, 'sheet_type', NEW.sheet_type, 'nest_type', NEW.nest_type, 'status', NEW.status, 'local_code', NEW.local_code, 'national_code', NEW.national_code, 'lat', NEW.lat, 'lon', NEW.lon, 'region_code', NEW.region_code, 'departement_code', NEW.departement_code, 'commune_insee', NEW.commune_insee, 'lieu_dit', NEW.lieu_dit, 'sector_id', NEW.sector_id, 'pair_found_on', NEW.pair_found_on, 'nest_found_on', NEW.nest_found_on, 'first_visit_on', NEW.first_visit_on, 'laying_estimated_on', NEW.laying_estimated_on, 'fledging_on', NEW.fledging_on, 'harvest_on', NEW.harvest_on, 'harvest_precision', NEW.harvest_precision, 'brood_stage_first_visit', NEW.brood_stage_first_visit, 'drone_used', NEW.drone_used, 'drone_flights', NEW.drone_flights, 'eggs_count', NEW.eggs_count, 'laying_code', NEW.laying_code, 'eggs_unhatched', NEW.eggs_unhatched, 'chicks_max', NEW.chicks_max, 'chicks_dead_in_nest', NEW.chicks_dead_in_nest, 'chicks_missing', NEW.chicks_missing, 'chicks_ringed', NEW.chicks_ringed, 'fledged_before_harvest', NEW.fledged_before_harvest, 'fledged_after_harvest', NEW.fledged_after_harvest, 'fledged_ringed', NEW.fledged_ringed, 'dead_after_fledging', NEW.dead_after_fledging, 'failure_cause', NEW.failure_cause, 'habitat', NEW.habitat, 'protection_method', NEW.protection_method, 'stakes', NEW.stakes, 'protection_installed_on', NEW.protection_installed_on, 'protection_removed_on', NEW.protection_removed_on, 'protection_moves', json(NEW.protection_moves), 'male_identity', NEW.male_identity, 'male_tag_code', NEW.male_tag_code, 'male_ring', NEW.male_ring, 'male_melanistic', NEW.male_melanistic, 'female_identity', NEW.female_identity, 'female_tag_code', NEW.female_tag_code, 'female_ring', NEW.female_ring, 'female_melanistic', NEW.female_melanistic, 'farmer_agreement', NEW.farmer_agreement, 'farmer_contacted_on', NEW.farmer_contacted_on, 'remarks', NEW.remarks, 'created_at', NEW.created_at, 'updated_at', NEW.updated_at, 'deleted_at', NEW.deleted_at),
        COALESCE(c.actor_id, NEW.updated_by),
        COALESCE(c.actor_role, (SELECT role FROM users WHERE id = COALESCE(c.actor_id, NEW.updated_by))),
        COALESCE(c.via, 'system'),
        c.reason,
        CASE WHEN c.entity_type = 'nest' AND c.entity_id = NEW.id THEN c.reverted_to END,
        c.batch_id,
        COALESCE(c.at, strftime('%Y-%m-%dT%H:%M:%fZ', 'now'))
    FROM (SELECT 1) LEFT JOIN change_context c ON c.id = 1;
END;

CREATE TRIGGER nests_version_purge AFTER DELETE ON nests
BEGIN
    DELETE FROM content_versions WHERE entity_type = 'nest' AND entity_id = OLD.id;
END;

CREATE TRIGGER nest_visits_version_insert AFTER INSERT ON nest_visits
BEGIN
    INSERT INTO content_versions (entity_type, entity_id, version, kind, snapshot, actor_id, actor_role, via, reason, reverted_to, batch_id, created_at)
    SELECT 'nest_visit', NEW.id, COALESCE((SELECT MAX(version) FROM content_versions WHERE entity_type = 'nest_visit' AND entity_id = NEW.id), 0) + 1,
        CASE WHEN c.entity_type = 'nest_visit' AND c.entity_id = NEW.id AND c.kind IS NOT NULL THEN c.kind ELSE 'create' END,
        json_object('id', NEW.id, 'nest_id', NEW.nest_id, 'author_id', NEW.author_id, 'visited_at', NEW.visited_at, 'eggs_seen', NEW.eggs_seen, 'chicks_seen', NEW.chicks_seen, 'notes', NEW.notes, 'created_at', NEW.created_at, 'updated_at', NEW.updated_at, 'deleted_at', NEW.deleted_at),
        COALESCE(c.actor_id, NEW.updated_by, NEW.author_id),
        COALESCE(c.actor_role, (SELECT role FROM users WHERE id = COALESCE(c.actor_id, NEW.updated_by, NEW.author_id))),
        COALESCE(c.via, 'system'),
        c.reason,
        CASE WHEN c.entity_type = 'nest_visit' AND c.entity_id = NEW.id THEN c.reverted_to END,
        c.batch_id,
        COALESCE(c.at, strftime('%Y-%m-%dT%H:%M:%fZ', 'now'))
    FROM (SELECT 1) LEFT JOIN change_context c ON c.id = 1;
END;

CREATE TRIGGER nest_visits_version_update AFTER UPDATE ON nest_visits
WHEN OLD.nest_id IS NOT NEW.nest_id OR OLD.visited_at IS NOT NEW.visited_at OR OLD.eggs_seen IS NOT NEW.eggs_seen OR OLD.chicks_seen IS NOT NEW.chicks_seen OR OLD.notes IS NOT NEW.notes OR OLD.deleted_at IS NOT NEW.deleted_at
BEGIN

    INSERT INTO content_versions (entity_type, entity_id, version, kind, snapshot, actor_id, actor_role, via, reason, reverted_to, batch_id, created_at)
    SELECT 'nest_visit', NEW.id, COALESCE((SELECT MAX(version) FROM content_versions WHERE entity_type = 'nest_visit' AND entity_id = NEW.id), 0) + 1,
        CASE WHEN c.entity_type = 'nest_visit' AND c.entity_id = NEW.id AND c.kind IS NOT NULL THEN c.kind WHEN OLD.deleted_at IS NULL AND NEW.deleted_at IS NOT NULL THEN 'trash' WHEN OLD.deleted_at IS NOT NULL AND NEW.deleted_at IS NULL THEN 'restore' ELSE 'update' END,
        json_object('id', NEW.id, 'nest_id', NEW.nest_id, 'author_id', NEW.author_id, 'visited_at', NEW.visited_at, 'eggs_seen', NEW.eggs_seen, 'chicks_seen', NEW.chicks_seen, 'notes', NEW.notes, 'created_at', NEW.created_at, 'updated_at', NEW.updated_at, 'deleted_at', NEW.deleted_at),
        COALESCE(c.actor_id, NEW.updated_by),
        COALESCE(c.actor_role, (SELECT role FROM users WHERE id = COALESCE(c.actor_id, NEW.updated_by))),
        COALESCE(c.via, 'system'),
        c.reason,
        CASE WHEN c.entity_type = 'nest_visit' AND c.entity_id = NEW.id THEN c.reverted_to END,
        c.batch_id,
        COALESCE(c.at, strftime('%Y-%m-%dT%H:%M:%fZ', 'now'))
    FROM (SELECT 1) LEFT JOIN change_context c ON c.id = 1;
END;

CREATE TRIGGER nest_visits_version_purge AFTER DELETE ON nest_visits
BEGIN
    DELETE FROM content_versions WHERE entity_type = 'nest_visit' AND entity_id = OLD.id;
END;

CREATE TRIGGER nest_chicks_version_insert AFTER INSERT ON nest_chicks
BEGIN
    INSERT INTO content_versions (entity_type, entity_id, version, kind, snapshot, actor_id, actor_role, via, reason, reverted_to, batch_id, created_at)
    SELECT 'nest_chick', NEW.id, COALESCE((SELECT MAX(version) FROM content_versions WHERE entity_type = 'nest_chick' AND entity_id = NEW.id), 0) + 1,
        CASE WHEN c.entity_type = 'nest_chick' AND c.entity_id = NEW.id AND c.kind IS NOT NULL THEN c.kind ELSE 'create' END,
        json_object('id', NEW.id, 'nest_id', NEW.nest_id, 'author_id', NEW.author_id, 'ring_number', NEW.ring_number, 'weight_g', NEW.weight_g, 'sex', NEW.sex, 'wing_mm', NEW.wing_mm, 'ringed_on', NEW.ringed_on, 'age_days', NEW.age_days, 'birth_on', NEW.birth_on, 'created_at', NEW.created_at, 'updated_at', NEW.updated_at, 'deleted_at', NEW.deleted_at),
        COALESCE(c.actor_id, NEW.updated_by, NEW.author_id),
        COALESCE(c.actor_role, (SELECT role FROM users WHERE id = COALESCE(c.actor_id, NEW.updated_by, NEW.author_id))),
        COALESCE(c.via, 'system'),
        c.reason,
        CASE WHEN c.entity_type = 'nest_chick' AND c.entity_id = NEW.id THEN c.reverted_to END,
        c.batch_id,
        COALESCE(c.at, strftime('%Y-%m-%dT%H:%M:%fZ', 'now'))
    FROM (SELECT 1) LEFT JOIN change_context c ON c.id = 1;
END;

CREATE TRIGGER nest_chicks_version_update AFTER UPDATE ON nest_chicks
WHEN OLD.nest_id IS NOT NEW.nest_id OR OLD.ring_number IS NOT NEW.ring_number OR OLD.weight_g IS NOT NEW.weight_g OR OLD.sex IS NOT NEW.sex OR OLD.wing_mm IS NOT NEW.wing_mm OR OLD.ringed_on IS NOT NEW.ringed_on OR OLD.age_days IS NOT NEW.age_days OR OLD.birth_on IS NOT NEW.birth_on OR OLD.deleted_at IS NOT NEW.deleted_at
BEGIN

    INSERT INTO content_versions (entity_type, entity_id, version, kind, snapshot, actor_id, actor_role, via, reason, reverted_to, batch_id, created_at)
    SELECT 'nest_chick', NEW.id, COALESCE((SELECT MAX(version) FROM content_versions WHERE entity_type = 'nest_chick' AND entity_id = NEW.id), 0) + 1,
        CASE WHEN c.entity_type = 'nest_chick' AND c.entity_id = NEW.id AND c.kind IS NOT NULL THEN c.kind WHEN OLD.deleted_at IS NULL AND NEW.deleted_at IS NOT NULL THEN 'trash' WHEN OLD.deleted_at IS NOT NULL AND NEW.deleted_at IS NULL THEN 'restore' ELSE 'update' END,
        json_object('id', NEW.id, 'nest_id', NEW.nest_id, 'author_id', NEW.author_id, 'ring_number', NEW.ring_number, 'weight_g', NEW.weight_g, 'sex', NEW.sex, 'wing_mm', NEW.wing_mm, 'ringed_on', NEW.ringed_on, 'age_days', NEW.age_days, 'birth_on', NEW.birth_on, 'created_at', NEW.created_at, 'updated_at', NEW.updated_at, 'deleted_at', NEW.deleted_at),
        COALESCE(c.actor_id, NEW.updated_by),
        COALESCE(c.actor_role, (SELECT role FROM users WHERE id = COALESCE(c.actor_id, NEW.updated_by))),
        COALESCE(c.via, 'system'),
        c.reason,
        CASE WHEN c.entity_type = 'nest_chick' AND c.entity_id = NEW.id THEN c.reverted_to END,
        c.batch_id,
        COALESCE(c.at, strftime('%Y-%m-%dT%H:%M:%fZ', 'now'))
    FROM (SELECT 1) LEFT JOIN change_context c ON c.id = 1;
END;

CREATE TRIGGER nest_chicks_version_purge AFTER DELETE ON nest_chicks
BEGIN
    DELETE FROM content_versions WHERE entity_type = 'nest_chick' AND entity_id = OLD.id;
END;

CREATE TRIGGER photos_version_insert AFTER INSERT ON photos
BEGIN
    INSERT INTO content_versions (entity_type, entity_id, version, kind, snapshot, actor_id, actor_role, via, reason, reverted_to, batch_id, created_at)
    SELECT 'photo', NEW.id, COALESCE((SELECT MAX(version) FROM content_versions WHERE entity_type = 'photo' AND entity_id = NEW.id), 0) + 1,
        CASE WHEN c.entity_type = 'photo' AND c.entity_id = NEW.id AND c.kind IS NOT NULL THEN c.kind ELSE 'create' END,
        json_object('id', NEW.id, 'observation_id', NEW.observation_id, 'nest_id', NEW.nest_id, 'author_id', NEW.author_id, 'width', NEW.width, 'height', NEW.height, 'bytes', NEW.bytes, 'created_at', NEW.created_at, 'deleted_at', NEW.deleted_at),
        COALESCE(c.actor_id, NEW.author_id),
        COALESCE(c.actor_role, (SELECT role FROM users WHERE id = COALESCE(c.actor_id, NEW.author_id))),
        COALESCE(c.via, 'system'),
        c.reason,
        CASE WHEN c.entity_type = 'photo' AND c.entity_id = NEW.id THEN c.reverted_to END,
        c.batch_id,
        COALESCE(c.at, strftime('%Y-%m-%dT%H:%M:%fZ', 'now'))
    FROM (SELECT 1) LEFT JOIN change_context c ON c.id = 1;
END;

CREATE TRIGGER photos_version_update AFTER UPDATE ON photos
WHEN OLD.observation_id IS NOT NEW.observation_id OR OLD.nest_id IS NOT NEW.nest_id OR OLD.width IS NOT NEW.width OR OLD.height IS NOT NEW.height OR OLD.bytes IS NOT NEW.bytes OR OLD.deleted_at IS NOT NEW.deleted_at
BEGIN

    INSERT INTO content_versions (entity_type, entity_id, version, kind, snapshot, actor_id, actor_role, via, reason, reverted_to, batch_id, created_at)
    SELECT 'photo', NEW.id, COALESCE((SELECT MAX(version) FROM content_versions WHERE entity_type = 'photo' AND entity_id = NEW.id), 0) + 1,
        CASE WHEN c.entity_type = 'photo' AND c.entity_id = NEW.id AND c.kind IS NOT NULL THEN c.kind WHEN OLD.deleted_at IS NULL AND NEW.deleted_at IS NOT NULL THEN 'trash' WHEN OLD.deleted_at IS NOT NULL AND NEW.deleted_at IS NULL THEN 'restore' ELSE 'update' END,
        json_object('id', NEW.id, 'observation_id', NEW.observation_id, 'nest_id', NEW.nest_id, 'author_id', NEW.author_id, 'width', NEW.width, 'height', NEW.height, 'bytes', NEW.bytes, 'created_at', NEW.created_at, 'deleted_at', NEW.deleted_at),
        c.actor_id,
        COALESCE(c.actor_role, (SELECT role FROM users WHERE id = c.actor_id)),
        COALESCE(c.via, 'system'),
        c.reason,
        CASE WHEN c.entity_type = 'photo' AND c.entity_id = NEW.id THEN c.reverted_to END,
        c.batch_id,
        COALESCE(c.at, strftime('%Y-%m-%dT%H:%M:%fZ', 'now'))
    FROM (SELECT 1) LEFT JOIN change_context c ON c.id = 1;
END;

CREATE TRIGGER photos_version_purge AFTER DELETE ON photos
BEGIN
    DELETE FROM content_versions WHERE entity_type = 'photo' AND entity_id = OLD.id;
END;

CREATE TRIGGER field_days_version_insert AFTER INSERT ON field_days
BEGIN
    INSERT INTO content_versions (entity_type, entity_id, version, kind, snapshot, actor_id, actor_role, via, reason, reverted_to, batch_id, created_at)
    SELECT 'field_day', NEW.id, COALESCE((SELECT MAX(version) FROM content_versions WHERE entity_type = 'field_day' AND entity_id = NEW.id), 0) + 1,
        CASE WHEN c.entity_type = 'field_day' AND c.entity_id = NEW.id AND c.kind IS NOT NULL THEN c.kind ELSE 'create' END,
        json_object('id', NEW.id, 'author_id', NEW.author_id, 'day', NEW.day, 'km', NEW.km, 'duration_min', NEW.duration_min, 'mode', NEW.mode, 'sector_id', NEW.sector_id, 'notes', NEW.notes, 'staff', NEW.staff, 'created_at', NEW.created_at, 'updated_at', NEW.updated_at, 'deleted_at', NEW.deleted_at),
        COALESCE(c.actor_id, NEW.updated_by, NEW.author_id),
        COALESCE(c.actor_role, (SELECT role FROM users WHERE id = COALESCE(c.actor_id, NEW.updated_by, NEW.author_id))),
        COALESCE(c.via, 'system'),
        c.reason,
        CASE WHEN c.entity_type = 'field_day' AND c.entity_id = NEW.id THEN c.reverted_to END,
        c.batch_id,
        COALESCE(c.at, strftime('%Y-%m-%dT%H:%M:%fZ', 'now'))
    FROM (SELECT 1) LEFT JOIN change_context c ON c.id = 1;
END;

CREATE TRIGGER field_days_version_update AFTER UPDATE ON field_days
WHEN OLD.day IS NOT NEW.day OR OLD.km IS NOT NEW.km OR OLD.duration_min IS NOT NEW.duration_min OR OLD.mode IS NOT NEW.mode OR OLD.sector_id IS NOT NEW.sector_id OR OLD.notes IS NOT NEW.notes OR OLD.staff IS NOT NEW.staff OR OLD.deleted_at IS NOT NEW.deleted_at
BEGIN

    INSERT INTO content_versions (entity_type, entity_id, version, kind, snapshot, actor_id, actor_role, via, reason, reverted_to, batch_id, created_at)
    SELECT 'field_day', NEW.id, COALESCE((SELECT MAX(version) FROM content_versions WHERE entity_type = 'field_day' AND entity_id = NEW.id), 0) + 1,
        CASE WHEN c.entity_type = 'field_day' AND c.entity_id = NEW.id AND c.kind IS NOT NULL THEN c.kind WHEN OLD.deleted_at IS NULL AND NEW.deleted_at IS NOT NULL THEN 'trash' WHEN OLD.deleted_at IS NOT NULL AND NEW.deleted_at IS NULL THEN 'restore' ELSE 'update' END,
        json_object('id', NEW.id, 'author_id', NEW.author_id, 'day', NEW.day, 'km', NEW.km, 'duration_min', NEW.duration_min, 'mode', NEW.mode, 'sector_id', NEW.sector_id, 'notes', NEW.notes, 'staff', NEW.staff, 'created_at', NEW.created_at, 'updated_at', NEW.updated_at, 'deleted_at', NEW.deleted_at),
        COALESCE(c.actor_id, NEW.updated_by),
        COALESCE(c.actor_role, (SELECT role FROM users WHERE id = COALESCE(c.actor_id, NEW.updated_by))),
        COALESCE(c.via, 'system'),
        c.reason,
        CASE WHEN c.entity_type = 'field_day' AND c.entity_id = NEW.id THEN c.reverted_to END,
        c.batch_id,
        COALESCE(c.at, strftime('%Y-%m-%dT%H:%M:%fZ', 'now'))
    FROM (SELECT 1) LEFT JOIN change_context c ON c.id = 1;
END;

CREATE TRIGGER field_days_version_purge AFTER DELETE ON field_days
BEGIN
    DELETE FROM content_versions WHERE entity_type = 'field_day' AND entity_id = OLD.id;
END;

CREATE TRIGGER videos_version_insert AFTER INSERT ON videos
WHEN NEW.status = 'ready'
BEGIN
    INSERT INTO content_versions (entity_type, entity_id, version, kind, snapshot, actor_id, actor_role, via, reason, reverted_to, batch_id, created_at)
    SELECT 'video', NEW.id, COALESCE((SELECT MAX(version) FROM content_versions WHERE entity_type = 'video' AND entity_id = NEW.id), 0) + 1,
        CASE WHEN c.entity_type = 'video' AND c.entity_id = NEW.id AND c.kind IS NOT NULL THEN c.kind ELSE 'create' END,
        json_object('id', NEW.id, 'observation_id', NEW.observation_id, 'nest_id', NEW.nest_id, 'author_id', NEW.author_id, 'status', NEW.status, 'bytes', NEW.bytes, 'sha256', NEW.sha256, 'width', NEW.width, 'height', NEW.height, 'rotation', NEW.rotation, 'duration_ms', NEW.duration_ms, 'frame_rate', NEW.frame_rate, 'codec', NEW.codec, 'poster_width', NEW.poster_width, 'poster_height', NEW.poster_height, 'poster_bytes', NEW.poster_bytes, 'created_at', NEW.created_at, 'updated_at', NEW.updated_at, 'ready_at', NEW.ready_at, 'deleted_at', NEW.deleted_at),
        COALESCE(c.actor_id, NEW.author_id),
        COALESCE(c.actor_role, (SELECT role FROM users WHERE id = COALESCE(c.actor_id, NEW.author_id))),
        COALESCE(c.via, 'system'),
        c.reason,
        CASE WHEN c.entity_type = 'video' AND c.entity_id = NEW.id THEN c.reverted_to END,
        c.batch_id,
        COALESCE(c.at, strftime('%Y-%m-%dT%H:%M:%fZ', 'now'))
    FROM (SELECT 1) LEFT JOIN change_context c ON c.id = 1;
END;

CREATE TRIGGER videos_version_ready AFTER UPDATE ON videos
WHEN NEW.status = 'ready' AND OLD.status IS NOT 'ready'
BEGIN
    INSERT INTO content_versions (entity_type, entity_id, version, kind, snapshot, actor_id, actor_role, via, reason, reverted_to, batch_id, created_at)
    SELECT 'video', NEW.id, COALESCE((SELECT MAX(version) FROM content_versions WHERE entity_type = 'video' AND entity_id = NEW.id), 0) + 1,
        CASE WHEN c.entity_type = 'video' AND c.entity_id = NEW.id AND c.kind IS NOT NULL THEN c.kind ELSE 'create' END,
        json_object('id', NEW.id, 'observation_id', NEW.observation_id, 'nest_id', NEW.nest_id, 'author_id', NEW.author_id, 'status', NEW.status, 'bytes', NEW.bytes, 'sha256', NEW.sha256, 'width', NEW.width, 'height', NEW.height, 'rotation', NEW.rotation, 'duration_ms', NEW.duration_ms, 'frame_rate', NEW.frame_rate, 'codec', NEW.codec, 'poster_width', NEW.poster_width, 'poster_height', NEW.poster_height, 'poster_bytes', NEW.poster_bytes, 'created_at', NEW.created_at, 'updated_at', NEW.updated_at, 'ready_at', NEW.ready_at, 'deleted_at', NEW.deleted_at),
        COALESCE(c.actor_id, NEW.author_id),
        COALESCE(c.actor_role, (SELECT role FROM users WHERE id = COALESCE(c.actor_id, NEW.author_id))),
        COALESCE(c.via, 'system'),
        c.reason,
        CASE WHEN c.entity_type = 'video' AND c.entity_id = NEW.id THEN c.reverted_to END,
        c.batch_id,
        COALESCE(c.at, strftime('%Y-%m-%dT%H:%M:%fZ', 'now'))
    FROM (SELECT 1) LEFT JOIN change_context c ON c.id = 1;
END;

CREATE TRIGGER videos_version_update AFTER UPDATE ON videos
WHEN NEW.status = 'ready' AND OLD.status = 'ready' AND (OLD.observation_id IS NOT NEW.observation_id OR OLD.nest_id IS NOT NEW.nest_id OR OLD.status IS NOT NEW.status OR OLD.bytes IS NOT NEW.bytes OR OLD.sha256 IS NOT NEW.sha256 OR OLD.width IS NOT NEW.width OR OLD.height IS NOT NEW.height OR OLD.rotation IS NOT NEW.rotation OR OLD.duration_ms IS NOT NEW.duration_ms OR OLD.frame_rate IS NOT NEW.frame_rate OR OLD.codec IS NOT NEW.codec OR OLD.poster_width IS NOT NEW.poster_width OR OLD.poster_height IS NOT NEW.poster_height OR OLD.poster_bytes IS NOT NEW.poster_bytes OR OLD.ready_at IS NOT NEW.ready_at OR OLD.deleted_at IS NOT NEW.deleted_at)
BEGIN

    INSERT INTO content_versions (entity_type, entity_id, version, kind, snapshot, actor_id, actor_role, via, reason, reverted_to, batch_id, created_at)
    SELECT 'video', NEW.id, COALESCE((SELECT MAX(version) FROM content_versions WHERE entity_type = 'video' AND entity_id = NEW.id), 0) + 1,
        CASE WHEN c.entity_type = 'video' AND c.entity_id = NEW.id AND c.kind IS NOT NULL THEN c.kind WHEN OLD.deleted_at IS NULL AND NEW.deleted_at IS NOT NULL THEN 'trash' WHEN OLD.deleted_at IS NOT NULL AND NEW.deleted_at IS NULL THEN 'restore' ELSE 'update' END,
        json_object('id', NEW.id, 'observation_id', NEW.observation_id, 'nest_id', NEW.nest_id, 'author_id', NEW.author_id, 'status', NEW.status, 'bytes', NEW.bytes, 'sha256', NEW.sha256, 'width', NEW.width, 'height', NEW.height, 'rotation', NEW.rotation, 'duration_ms', NEW.duration_ms, 'frame_rate', NEW.frame_rate, 'codec', NEW.codec, 'poster_width', NEW.poster_width, 'poster_height', NEW.poster_height, 'poster_bytes', NEW.poster_bytes, 'created_at', NEW.created_at, 'updated_at', NEW.updated_at, 'ready_at', NEW.ready_at, 'deleted_at', NEW.deleted_at),
        c.actor_id,
        COALESCE(c.actor_role, (SELECT role FROM users WHERE id = c.actor_id)),
        COALESCE(c.via, 'system'),
        c.reason,
        CASE WHEN c.entity_type = 'video' AND c.entity_id = NEW.id THEN c.reverted_to END,
        c.batch_id,
        COALESCE(c.at, strftime('%Y-%m-%dT%H:%M:%fZ', 'now'))
    FROM (SELECT 1) LEFT JOIN change_context c ON c.id = 1;
END;

CREATE TRIGGER videos_version_purge AFTER DELETE ON videos
BEGIN
    DELETE FROM content_versions WHERE entity_type = 'video' AND entity_id = OLD.id;
END;

CREATE TRIGGER content_versions_append_only AFTER UPDATE ON content_versions
WHEN NEW.id IS NOT OLD.id OR NEW.entity_type IS NOT OLD.entity_type OR NEW.entity_id IS NOT OLD.entity_id OR NEW.version IS NOT OLD.version OR NEW.kind IS NOT OLD.kind OR NEW.via IS NOT OLD.via OR NEW.created_at IS NOT OLD.created_at OR NEW.reverted_to IS NOT OLD.reverted_to OR NEW.batch_id IS NOT OLD.batch_id OR (NEW.actor_id IS NOT NULL AND NEW.actor_id IS NOT OLD.actor_id)
BEGIN
    SELECT RAISE(ABORT, 'content_versions is append-only');
END;

CREATE TRIGGER content_versions_keep_live BEFORE DELETE ON content_versions
WHEN (OLD.entity_type = 'observation' AND EXISTS (SELECT 1 FROM observations WHERE id = OLD.entity_id)) OR (OLD.entity_type = 'nest' AND EXISTS (SELECT 1 FROM nests WHERE id = OLD.entity_id)) OR (OLD.entity_type = 'nest_visit' AND EXISTS (SELECT 1 FROM nest_visits WHERE id = OLD.entity_id)) OR (OLD.entity_type = 'nest_chick' AND EXISTS (SELECT 1 FROM nest_chicks WHERE id = OLD.entity_id)) OR (OLD.entity_type = 'photo' AND EXISTS (SELECT 1 FROM photos WHERE id = OLD.entity_id)) OR (OLD.entity_type = 'field_day' AND EXISTS (SELECT 1 FROM field_days WHERE id = OLD.entity_id)) OR (OLD.entity_type = 'video' AND EXISTS (SELECT 1 FROM videos WHERE id = OLD.entity_id))
BEGIN
    SELECT RAISE(ABORT, 'versions of live content cannot be deleted');
END;


CREATE TABLE admin_events_new (
    id TEXT PRIMARY KEY,
    actor_id TEXT NOT NULL,
    actor_pseudonym TEXT NOT NULL,
    action TEXT NOT NULL CHECK (action IN ('user_approved', 'user_rejected', 'user_suspended', 'user_reactivated', 'user_deleted', 'role_changed', 'user_staff_changed', 'reset_code_issued', 'mfa_reset', 'content_deleted', 'content_restored', 'content_purged', 'content_updated', 'sector_created', 'sector_updated', 'sector_deleted', 'report_dismissed', 'report_actioned', 'snapshot_refreshed', 'membership_card_viewed', 'membership_card_verified', 'membership_card_requested', 'content_reverted', 'content_bulk_reverted')),
    target_type TEXT NOT NULL CHECK (target_type IN ('user', 'observation', 'nest', 'nest_visit', 'nest_chick', 'photo', 'video', 'field_day', 'sector', 'snapshot')),
    target_id TEXT NOT NULL,
    detail TEXT NOT NULL DEFAULT '{}' CHECK (json_valid(detail)),
    at TEXT NOT NULL
);
INSERT INTO admin_events_new SELECT id, actor_id, actor_pseudonym, action, target_type, target_id, detail, at FROM admin_events;
DROP TABLE admin_events;
ALTER TABLE admin_events_new RENAME TO admin_events;
CREATE INDEX admin_events_at ON admin_events (at);
CREATE INDEX admin_events_target ON admin_events (target_type, target_id);
