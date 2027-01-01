-- Shared filer registry: one row per FILER_ID, the newest FILERNAME_CD row.
-- Used by every section that needs to turn a filer_id into a name
-- (candidates, committees, ballot measures, lobbying).
-- NO address, phone or email columns -- FILERNAME_CD has them, we never load them.
DROP TABLE IF EXISTS filers_fts;
DROP TABLE IF EXISTS filers;

CREATE TABLE filers (
  id            INTEGER PRIMARY KEY,
  filer_id      TEXT NOT NULL UNIQUE,
  filer_type    TEXT,            -- FILERNAME_CD.FILER_TYPE, e.g. 'RECIPIENT COMMITTEE', 'CANDIDATE/OFFICEHOLDER'
  status        TEXT,            -- 'ACTIVE', 'TERMINATED', ...
  naml          TEXT,            -- last name / organization name
  namf          TEXT,            -- first name (people only)
  namt          TEXT,            -- title
  nams          TEXT,            -- suffix
  display_name  TEXT NOT NULL,   -- "FIRST LAST" for people, NAML for organizations
  effect_dt     TEXT,            -- ISO date of the FILERNAME_CD row used
  name_rows     INTEGER NOT NULL -- how many FILERNAME_CD rows this filer had (name changes)
);

-- FILER_XREF_CD: legacy ids. A FILER_ID found in CVR_CAMPAIGN_DISCLOSURE_CD
-- (and other filing tables) is sometimes an old XREF_ID, not the canonical
-- FILER_ID that FILERNAME_CD/FILER_LINKS_CD use. 1:1 both ways (458,832
-- rows, no duplicates either side). Always resolve through here first.
DROP TABLE IF EXISTS filer_xrefs;
CREATE TABLE filer_xrefs (
  xref_id  TEXT PRIMARY KEY,
  filer_id TEXT NOT NULL
);
