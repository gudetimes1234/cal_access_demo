-- Schema for the NEW, separate Postgres database cal_access_duckdb_spike.
-- Mirrors the shape of the main ingest's final tables (filings, contributions,
-- rejected_rows, ingest_runs) from priv/repo/migrations/* in the main
-- worktree, adapted for this spike: no staging tables (DuckDB does that part
-- in-process), run identified by a text run_label instead of an Ecto-managed
-- bigserial ingest_run_id, and no is_active swap (this is a comparison
-- spike, not something an app reads from).
CREATE TABLE IF NOT EXISTS ingest_runs (
  id BIGSERIAL PRIMARY KEY,
  run_label TEXT NOT NULL UNIQUE,
  source_cycle TEXT NOT NULL,
  zip_sha256 TEXT NOT NULL,
  started_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  finished_at TIMESTAMPTZ,
  status TEXT NOT NULL DEFAULT 'running',

  rcpt_rows_read BIGINT NOT NULL DEFAULT 0,
  rcpt_rows_loaded BIGINT NOT NULL DEFAULT 0,
  rcpt_rows_out_of_cycle BIGINT NOT NULL DEFAULT 0,
  rcpt_rows_superseded BIGINT NOT NULL DEFAULT 0,
  rcpt_rows_excluded_form_type BIGINT NOT NULL DEFAULT 0,
  rcpt_rows_rejected BIGINT NOT NULL DEFAULT 0,
  rcpt_memo_x_count BIGINT NOT NULL DEFAULT 0,
  rcpt_memo_zero_count BIGINT NOT NULL DEFAULT 0,
  rcpt_unmatched_496_in_period_count BIGINT NOT NULL DEFAULT 0,
  rcpt_possible_duplicate_496_count BIGINT NOT NULL DEFAULT 0,
  rcpt_orphan_no_cover_count BIGINT NOT NULL DEFAULT 0,

  cvr_rows_read BIGINT NOT NULL DEFAULT 0,
  cvr_rows_loaded BIGINT NOT NULL DEFAULT 0,
  cvr_rows_not_needed BIGINT NOT NULL DEFAULT 0,
  cvr_rows_superseded BIGINT NOT NULL DEFAULT 0,
  cvr_rows_rejected BIGINT NOT NULL DEFAULT 0
);

CREATE TABLE IF NOT EXISTS filings (
  id BIGSERIAL PRIMARY KEY,
  run_label TEXT NOT NULL,
  filing_id TEXT NOT NULL,
  amend_id INT NOT NULL,
  filer_id TEXT,
  filer_naml TEXT,
  form_type TEXT,
  rpt_date DATE,
  from_date DATE,
  thru_date DATE,
  elect_date DATE,
  UNIQUE (run_label, filing_id)
);

CREATE TABLE IF NOT EXISTS contributions (
  id BIGSERIAL PRIMARY KEY,
  run_label TEXT NOT NULL,
  filing_id TEXT NOT NULL,
  amend_id INT NOT NULL,
  line_item TEXT,
  tran_id TEXT,
  ctrib_naml TEXT,
  ctrib_namf TEXT,
  ctrib_city TEXT,
  ctrib_st TEXT,
  ctrib_emp TEXT,
  ctrib_occ TEXT,
  form_type TEXT,
  memo_code TEXT,
  tran_type TEXT,
  entity_cd TEXT,
  rcpt_date DATE,
  amount NUMERIC,
  unmatched_496_in_period BOOLEAN NOT NULL DEFAULT false,
  possible_duplicate_496 BOOLEAN NOT NULL DEFAULT false,
  has_no_cover_page BOOLEAN NOT NULL DEFAULT false,
  UNIQUE (run_label, filing_id, amend_id, form_type, line_item)
);

CREATE TABLE IF NOT EXISTS rejected_rows (
  id BIGSERIAL PRIMARY KEY,
  run_label TEXT NOT NULL,
  source_file TEXT NOT NULL,
  line_number BIGINT,
  column_name TEXT,
  reason TEXT NOT NULL
);
