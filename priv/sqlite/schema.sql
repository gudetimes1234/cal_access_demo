-- SQLite schema for the shipped read-only datastore. Created by
-- `mix calaccess.build_sqlite` with the sqlite3 CLI BEFORE DuckDB attaches
-- the file and fills the tables (03_load_sqlite.sql), so that the real
-- SQLite DDL (INTEGER PRIMARY KEY rowids, NOT NULLs, the FTS5 virtual table
-- in post.sql) is what ends up in the file, not DuckDB's guess at it.
--
-- Money is stored in integer cents: SQLite has no DECIMAL, and summing
-- doubles would drift from the Postgres NUMERIC total this file must match
-- ($1,629,632,126.89 for the 2023-2024 cycle under the filing-period rule; docs/rules.md "Gift dates").
-- Dates are ISO-8601 text ('YYYY-MM-DD'), which sorts correctly.
-- Booleans are 0/1 INTEGER.
--
-- Deliberately absent (Never-rules): street addresses, phone numbers,
-- emails, reject logs, raw lines. `ctrib_city`/`ctrib_st` are the only
-- location columns, exactly as in the Postgres `contributions` table.

CREATE TABLE meta (
  key   TEXT PRIMARY KEY,
  value TEXT NOT NULL
);

CREATE TABLE filings (
  id          INTEGER PRIMARY KEY,
  filing_id   TEXT NOT NULL,
  amend_id    INTEGER NOT NULL,
  filer_id    TEXT,
  filer_naml  TEXT,
  form_type   TEXT,
  rpt_date    TEXT,
  from_date   TEXT,
  thru_date   TEXT,
  elect_date  TEXT
);

CREATE TABLE contributions (
  id                       INTEGER PRIMARY KEY,
  filing_id                TEXT NOT NULL,
  amend_id                 INTEGER NOT NULL,
  line_item                TEXT,
  tran_id                  TEXT,
  ctrib_naml               TEXT,
  ctrib_namf               TEXT,
  ctrib_city               TEXT,
  ctrib_st                 TEXT,
  ctrib_emp                TEXT,
  ctrib_occ                TEXT,
  form_type                TEXT,
  memo_code                TEXT,
  tran_type                TEXT,
  entity_cd                TEXT,
  rcpt_date                TEXT,
  amount_cents             INTEGER NOT NULL,
  unmatched_496_in_period  INTEGER NOT NULL,
  possible_duplicate_496   INTEGER NOT NULL,
  has_no_cover_page        INTEGER NOT NULL,
  -- 1 when the gift's own date falls outside its filing's stated period.
  -- Kept because the filing's period is inside the cycle (docs/rules.md
  -- "Gift dates"); shown as filed with "may be a typo", never corrected.
  date_outside_period      INTEGER NOT NULL DEFAULT 0,
  -- The filing's committee name, copied here so advanced search can match
  -- recipient text through one FTS table (gift_fts, post.sql).
  recipient_naml           TEXT,
  -- "FIRST LAST" as one string, the column the FTS5 trigram index is built
  -- over (post.sql). Search matches each typed word anywhere in it.
  donor_name               TEXT NOT NULL
);

-- Reported totals from SMRY_CD for each loaded filing's winning amendment:
-- Schedule A (monetary) and C (nonmonetary), lines 1 (itemized this
-- period), 2 (unitemized this period), 3 (total this period). Never the
-- F460 summary-page row, which mixes this-period and year-to-date columns.
CREATE TABLE filing_totals (
  filing_id     TEXT NOT NULL,
  amend_id      INTEGER NOT NULL,
  schedule      TEXT NOT NULL,
  line_item     INTEGER NOT NULL,
  amount_cents  INTEGER,
  PRIMARY KEY (filing_id, amend_id, schedule, line_item)
);
