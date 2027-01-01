CREATE INDEX ballot_measure_links_group_idx ON ballot_measure_links (group_key, sup_opp, filer_id);
CREATE INDEX ballot_measure_links_filer_idx ON ballot_measure_links (filer_id);
CREATE INDEX measures_rank_idx ON measures (largest_committee_cents DESC);
