CREATE INDEX ballot_measure_links_group_idx ON ballot_measure_links (group_key, filer_id);
CREATE INDEX ballot_measure_links_filer_idx ON ballot_measure_links (filer_id);
