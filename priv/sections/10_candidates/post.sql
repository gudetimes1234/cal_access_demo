CREATE INDEX candidate_links_candidate_idx ON candidate_links (candidate_filer_id);
CREATE INDEX candidate_links_committee_idx ON candidate_links (committee_filer_id);
CREATE INDEX candidates_filer_idx ON candidates (filer_id);
CREATE INDEX candidate_names_filer_idx ON candidate_names (filer_id);
CREATE INDEX IF NOT EXISTS candidate_races_filer_idx ON candidate_races(filer_id, election_year DESC);
