-- Contributor committee IDs (prompt 25, part A3). RCPT_CD.CMTE_ID is the ID
-- the filer typed for a contributor that is itself a committee. One row per
-- loaded gift that has one (47,063 of 1,147,591). Kept beside
-- `contributions`, never inside it, so the gift rules and totals are untouched.
DROP TABLE IF EXISTS contributor_ids;
CREATE TABLE contributor_ids (
  contribution_id INTEGER PRIMARY KEY,   -- contributions.id
  cmte_id         TEXT NOT NULL,         -- as filed, trimmed, never altered
  filer_id        TEXT                   -- canonical filer it matches, or NULL:
                                         -- filers.filer_id directly, else filer_xrefs(xref_id) -> filer_id.
                                         -- Never guessed from a name.
);
