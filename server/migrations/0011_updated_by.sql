ALTER TABLE observations ADD COLUMN updated_by TEXT;
ALTER TABLE nests ADD COLUMN updated_by TEXT;
ALTER TABLE nest_visits ADD COLUMN updated_by TEXT;
ALTER TABLE nest_chicks ADD COLUMN updated_by TEXT;
