-- Load the rows classified by 02_classify.sql (same DuckDB session) into
-- Postgres: `loaded` rows only into filings/contributions, a per-run
-- summary into ingest_runs, and classification-time rejects into
-- rejected_rows (never with the raw line, per the Never-rule).
--
-- Variables set by the caller: run_label, pg_conninfo, zip_sha256, source_cycle.

INSTALL postgres;
LOAD postgres;

ATTACH IF NOT EXISTS getvariable('pg_conninfo') AS pg (TYPE postgres);

CALL postgres_execute('pg',
  'INSERT INTO ingest_runs (run_label, source_cycle, zip_sha256, status) VALUES (' ||
  '''' || getvariable('run_label') || ''', ''' || getvariable('source_cycle') || ''', ''' ||
  getvariable('zip_sha256') || ''', ''running'')');

-- ===================== Load into Postgres (loaded rows only) =====================

INSERT INTO pg.filings (run_label, filing_id, amend_id, filer_id, filer_naml, form_type, rpt_date,
                         from_date, thru_date, elect_date)
  SELECT getvariable('run_label'), c.filing_id, c.amend_id_int, c.filer_id, c.filer_naml,
         c.form_type, calaccess_parse_date(c.rpt_date), c.from_date_parsed, c.thru_date_parsed,
         calaccess_parse_date(c.elect_date)
  FROM cvr_raw c JOIN cvr_final cf ON cf.stg_id = c.stg_id WHERE cf.bucket = 'loaded';

INSERT INTO pg.contributions (run_label, filing_id, amend_id, line_item, tran_id, ctrib_naml,
                               ctrib_namf, ctrib_city, ctrib_st, ctrib_emp, ctrib_occ, form_type,
                               memo_code, tran_type, entity_cd, rcpt_date, amount,
                               unmatched_496_in_period, possible_duplicate_496, has_no_cover_page)
  SELECT getvariable('run_label'), filing_id, amend_id, line_item, tran_id, ctrib_naml, ctrib_namf,
         ctrib_city, ctrib_st, ctrib_emp, ctrib_occ, form_type, memo_code, tran_type, entity_cd,
         rcpt_date, amount, unmatched_496_in_period, possible_duplicate_496, has_no_cover_page
  FROM rcpt_final WHERE bucket = 'loaded';

-- Classification-time rejects (never the raw line). A structural CSV
-- reject from step 01 has no stg_id here (it never made it into the
-- Parquet file at all); those are logged separately by 01's own
-- rcpt_rejects_log/cvr_rejects_log tables, which the mix task rolls into
-- the same rejected_rows table with their real TSV line numbers.
INSERT INTO pg.rejected_rows (run_label, source_file, line_number, column_name, reason)
  SELECT getvariable('run_label'), 'RCPT_CD.TSV', NULL, reject_column,
         CASE reject_column WHEN 'RCPT_DATE' THEN 'RCPT_DATE blank or not M/D/YYYY'
                             WHEN 'AMOUNT' THEN 'AMOUNT blank or not a number' END
  FROM rcpt_final WHERE bucket = 'rejected';

-- postgres_execute is a table function and cannot take a subquery
-- argument directly, so the UPDATE text is built into a variable first.
SET VARIABLE ingest_runs_update_sql = (
  SELECT '
  UPDATE ingest_runs SET
    status = ''complete'', finished_at = now(),
    rcpt_rows_read = ' || (SELECT count(*) FROM rcpt_raw) || ',
    rcpt_rows_loaded = ' || coalesce((SELECT n FROM rcpt_summary WHERE bucket = 'loaded'), 0) || ',
    rcpt_rows_out_of_cycle = ' || coalesce((SELECT n FROM rcpt_summary WHERE bucket = 'out_of_cycle'), 0) || ',
    rcpt_rows_superseded = ' ||
      (coalesce((SELECT n FROM rcpt_summary WHERE bucket = 'superseded_amendment'), 0) +
       coalesce((SELECT n FROM rcpt_summary WHERE bucket = 'superseded_memo_x'), 0) +
       coalesce((SELECT n FROM rcpt_summary WHERE bucket = 'superseded_496_dup'), 0)) || ',
    rcpt_rows_excluded_form_type = ' || coalesce((SELECT n FROM rcpt_summary WHERE bucket = 'excluded_form_type'), 0) || ',
    rcpt_rows_rejected = ' || coalesce((SELECT n FROM rcpt_summary WHERE bucket = 'rejected'), 0) || ',
    rcpt_memo_zero_count = ' || (SELECT count(*) FROM rcpt_final WHERE memo_code = '0' AND bucket <> 'rejected') || ',
    rcpt_unmatched_496_in_period_count = ' || (SELECT count(*) FROM rcpt_final WHERE unmatched_496_in_period) || ',
    rcpt_possible_duplicate_496_count = ' || (SELECT count(*) FROM rcpt_final WHERE possible_duplicate_496) || ',
    rcpt_orphan_no_cover_count = ' || (SELECT count(*) FROM rcpt_final WHERE has_no_cover_page AND bucket = 'loaded') || ',
    cvr_rows_read = ' || (SELECT count(*) FROM cvr_raw) || ',
    cvr_rows_loaded = ' || coalesce((SELECT n FROM cvr_summary WHERE bucket = 'loaded'), 0) || ',
    cvr_rows_not_needed = ' || coalesce((SELECT n FROM cvr_summary WHERE bucket = 'not_needed'), 0) || ',
    cvr_rows_superseded = ' || coalesce((SELECT n FROM cvr_summary WHERE bucket = 'superseded'), 0) || '
  WHERE run_label = ''' || getvariable('run_label') || ''''
);

CALL postgres_execute('pg', getvariable('ingest_runs_update_sql'));

SELECT 'RCPT' AS file, bucket, n FROM rcpt_summary
UNION ALL
SELECT 'CVR', bucket, n FROM cvr_summary
ORDER BY 1, 2;
