-- Filing history ("Electronic Filings" list): every filing a committee or
-- candidate has submitted, every amendment a row (docs/rules.md, "Filing
-- history"). NO address, phone or email columns.
DROP TABLE IF EXISTS filing_history_entries;

CREATE TABLE filing_history_entries (
  id          INTEGER PRIMARY KEY,
  filer_id    TEXT NOT NULL,   -- FILER_FILINGS_CD.FILER_ID, already canonical (see docs/rules.md)
  filing_id   TEXT NOT NULL,
  amend_id    INTEGER NOT NULL, -- FILING_SEQUENCE: 0 = original, 1.. = amendments
  form_id     TEXT,            -- e.g. 'F460'; decoded to a full title in Elixir
  period_id   TEXT,
  rpt_start   TEXT,            -- ISO date
  rpt_end     TEXT,            -- ISO date
  rpt_date    TEXT,            -- ISO date, the cover page's own "date signed"
  filing_date TEXT,            -- ISO date, when this (filing_id, amend_id) was received/processed
  is_latest   INTEGER NOT NULL -- 1 if amend_id = max(amend_id) for this filing_id
);
