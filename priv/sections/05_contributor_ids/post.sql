-- contribution_id is the primary key; the committee page looks rows up by it.
CREATE INDEX IF NOT EXISTS contributor_ids_filer_idx ON contributor_ids(filer_id);
