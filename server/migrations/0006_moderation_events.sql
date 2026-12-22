ALTER TABLE account_events ADD COLUMN reason TEXT CHECK (reason IS NULL OR reason IN ('inappropriate', 'harassment', 'personal_data', 'false_data', 'spam', 'other'));
ALTER TABLE account_events ADD COLUMN target_type TEXT;
ALTER TABLE account_events ADD COLUMN target_id TEXT;
