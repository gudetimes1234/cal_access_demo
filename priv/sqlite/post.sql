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

-- Advanced search (docs/rules.md "Advanced search"). A four-column trigram
-- index was tried first: 500 MB, and a phrase like "los angeles" timed out
-- cold on the 512 MB Fly machine. So: trigram only where substring search
-- is needed (employer; donor already has donor_fts), a plain index for a
-- whole, case-insensitive city name, and a tiny trigram index over the
-- 9,346 filing cover names for the recipient.
CREATE VIRTUAL TABLE employer_fts USING fts5(
  ctrib_emp,
  content='contributions',
  content_rowid='id',
  tokenize='trigram'
);
INSERT INTO employer_fts(employer_fts) VALUES ('rebuild');
CREATE VIRTUAL TABLE filing_name_fts USING fts5(
  filer_naml,
  content='filings',
  content_rowid='id',
  tokenize='trigram'
);
INSERT INTO filing_name_fts(filing_name_fts) VALUES ('rebuild');
CREATE INDEX contributions_city_idx ON contributions (ctrib_city COLLATE NOCASE, amount_cents DESC);
-- "50 largest" with only amount/date filters walks this index and stops.
CREATE INDEX contributions_amount_idx ON contributions (amount_cents DESC, rcpt_date);
-- Ranking FTS hits by amount without touching the 218 MB table: rowid ->
-- amount in ~20 MB, so a cold machine never random-reads the table for
-- every candidate (it did: 2-3 s cold for "retired").
CREATE INDEX contributions_id_amount_idx ON contributions (id, amount_cents);

ANALYZE;
VACUUM;
