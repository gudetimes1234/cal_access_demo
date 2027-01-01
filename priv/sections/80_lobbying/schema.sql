-- Lobbying: who paid whom, 2023-2024. Forms 625 (firm reports payments
-- received, schedule F625P2) and 635 (employer reports payments made,
-- F635P3B). See docs/rules.md ("Lobbying") for the counting rule.
-- NO address, phone or email columns. Ever.

DROP TABLE IF EXISTS lobby_payments;
DROP TABLE IF EXISTS lobby_filers;
DROP TABLE IF EXISTS lobby_pairs;
DROP TABLE IF EXISTS lobby_filings;
DROP TABLE IF EXISTS lobby_excluded;

-- One row per payment line on the winning amendment of an in-cycle
-- Form 625 or 635. `side` says who is reporting.
CREATE TABLE lobby_payments (
  id                INTEGER PRIMARY KEY,
  filing_id         TEXT NOT NULL,
  amend_id          INTEGER NOT NULL,
  line_item         TEXT,
  side              TEXT NOT NULL,   -- 'firm' (F625P2: received from an employer) | 'employer' (F635P3B: paid to a firm)
  filer_id          TEXT NOT NULL,   -- who filed
  other_name        TEXT,            -- the counterparty as written (EMPLR_NAML)
  other_key         TEXT NOT NULL,   -- folded counterparty name
  other_filer_id    TEXT,            -- counterparty's filer id when its own cover names match exactly one filer
  from_date         TEXT NOT NULL,
  thru_date         TEXT NOT NULL,
  rpt_date          TEXT,
  amount_cents      INTEGER NOT NULL, -- PER_TOTAL, this period only (never CUM_TOTAL)
  memo_y            INTEGER NOT NULL  -- MEMO_CODE = 'Y' (text memo attached; counted)
);

-- Firms (Form 625 filers) and employers (Form 635 filers) with an
-- in-cycle cover page.
CREATE TABLE lobby_filers (
  filer_id          TEXT NOT NULL,
  kind              TEXT NOT NULL,   -- 'firm' | 'employer'
  name              TEXT NOT NULL,   -- FILER_NAML on the latest in-cycle cover page
  name_key          TEXT NOT NULL,
  total_cents       INTEGER NOT NULL, -- firm: received (own F625P2); employer: paid (own F635P3B)
  other_side_cents  INTEGER,          -- what the other side reported about this filer, if its name resolved
  counterparties    INTEGER NOT NULL,
  filings_n         INTEGER NOT NULL,
  latest_rpt        TEXT,
  PRIMARY KEY (filer_id, kind)
);

-- Employer -> firm pairs, both sides' statements side by side.
CREATE TABLE lobby_pairs (
  id                INTEGER PRIMARY KEY,
  firm_filer_id     TEXT,
  firm_name         TEXT NOT NULL,
  firm_key          TEXT NOT NULL,
  employer_filer_id TEXT,
  employer_name     TEXT NOT NULL,
  employer_key      TEXT NOT NULL,
  firm_side_cents   INTEGER,         -- firm said it received (F625P2)
  employer_side_cents INTEGER,       -- employer said it paid (F635P3B)
  periods_n         INTEGER NOT NULL,
  agree_n           INTEGER NOT NULL -- periods where both sides match to the cent
);

CREATE TABLE lobby_filings (
  filing_id         TEXT PRIMARY KEY,
  amend_id          INTEGER NOT NULL,
  form_type         TEXT NOT NULL,   -- 'F625' | 'F635'
  filer_id          TEXT NOT NULL,
  from_date         TEXT,
  thru_date         TEXT,
  rpt_date          TEXT,
  rows_n            INTEGER NOT NULL,
  total_cents       INTEGER NOT NULL,
  summary_cents     INTEGER          -- the filing's own summary line (SMRY_CD), when present
);

CREATE TABLE lobby_excluded (
  reason            TEXT PRIMARY KEY,
  filings_n         INTEGER NOT NULL,
  rows_n            INTEGER NOT NULL,
  cents             INTEGER NOT NULL
);
