-- Run by `mix calaccess.build_sqlite` with the sqlite3 CLI AFTER DuckDB has
-- filled the tables. Indexes are built once here, after the bulk load,
-- never maintained row by row during it.

-- Committee page: contributions by filing, filings by filer.
CREATE INDEX contributions_filing_idx ON contributions (filing_id);
CREATE INDEX filings_filing_idx       ON filings (filing_id);
CREATE INDEX filings_filer_idx        ON filings (filer_id, rpt_date);

-- Donor search: one group = (last, first, city, employer).
CREATE INDEX contributions_donor_group_idx
  ON contributions (ctrib_naml, ctrib_namf, ctrib_city, ctrib_emp);

-- Substring name search. FTS5 trigram tokenizer: case-insensitive, matches
-- any 3+ character substring of `donor_name`, and also accelerates LIKE.
-- External-content table: the text lives in `contributions.donor_name`
-- (no second copy), rowid = contributions.id.
CREATE VIRTUAL TABLE donor_fts USING fts5(
  donor_name,
  content='contributions',
  content_rowid='id',
  tokenize='trigram'
);
INSERT INTO donor_fts(donor_fts) VALUES ('rebuild');

ANALYZE;
VACUUM;
