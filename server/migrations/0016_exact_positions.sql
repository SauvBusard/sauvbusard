DELETE FROM access_audit WHERE entity_type IN ('observation', 'nest');
DROP TABLE blur_state;
ALTER TABLE observations DROP COLUMN blur_lat;
ALTER TABLE observations DROP COLUMN blur_lon;
ALTER TABLE nests DROP COLUMN blur_lat;
ALTER TABLE nests DROP COLUMN blur_lon;
