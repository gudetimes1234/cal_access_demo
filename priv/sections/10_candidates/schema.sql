-- Candidates: office/party/district (FILER_TO_FILER_TYPE_CD) and the
-- committees they control (FILER_LINKS_CD). See docs/rules.md "Candidates".
-- NO address, phone or email columns. Ever.
DROP TABLE IF EXISTS candidate_links;
DROP TABLE IF EXISTS candidate_names;
DROP TABLE IF EXISTS candidates_fts;
DROP TABLE IF EXISTS candidates;

CREATE TABLE candidates (
  id                INTEGER PRIMARY KEY,
  filer_id          TEXT NOT NULL UNIQUE,  -- canonical filers.filer_id
  office            TEXT,                  -- decoded RACE (LOOKUP_CODES_CD 30000), 'not reported' if missing
  party             TEXT,                  -- decoded PARTY_CD (LOOKUP_CODES_CD 16000), 'not reported' if missing
  district          TEXT,                  -- decoded DISTRICT_CD (LOOKUP_CODES_CD 17000), 'not reported' if missing
  session_id        TEXT,                  -- session of the row used (newest EFFECT_DT)
  effect_dt         TEXT
);

-- One row per FILER_LINKS_CD row (abs(LINK_TYPE) = 12011, "candidate
-- controls this committee"), with the candidate/committee side resolved by
-- filer_type rather than trusted A/B position (docs/rules.md). Rows where
-- direction can't be resolved are left out.
CREATE TABLE candidate_links (
  id                  INTEGER PRIMARY KEY,
  candidate_filer_id  TEXT NOT NULL,
  committee_filer_id  TEXT NOT NULL,
  session_id          TEXT,
  link_type           TEXT,    -- raw FILER_LINKS_CD.LINK_TYPE ('12011' or '-12011')
  active              INTEGER NOT NULL, -- 1 when termination_dt IS NULL, else 0
  effect_dt           TEXT,
  termination_dt      TEXT
);

-- Other names a candidate filer has been on file under (FILERNAME_CD),
-- distinct from the filer's current display_name (filers.display_name).
-- See docs/rules.md "Candidates".
CREATE TABLE candidate_names (
  filer_id   TEXT NOT NULL,
  name       TEXT NOT NULL,
  effect_dt  TEXT
);
