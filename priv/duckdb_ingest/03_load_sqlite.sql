-- Load the rows classified by 02_classify.sql (same DuckDB session) into
-- the SQLite file the app ships with. `loaded` rows only, into tables that
-- priv/sqlite/schema.sql already created. Reject logs and per-run summary
-- counters are NOT written here (Never-rule: no reject logs in the file);
-- the counts go into `meta` as plain key/value text so the app can show
-- "rows read / loaded / rejected" and the data-as-of date.
--
-- Same rule text, different target: the only changes versus
-- 03_load_postgres.sql are type adaptations for SQLite --
--   DECIMAL(18,2) amount  -> INTEGER cents
--   DATE                  -> 'YYYY-MM-DD' text
--   BOOLEAN               -> 0/1
-- plus the `donor_name` search column and the `filing_totals` table from
-- SMRY_CD (lib/cal_access/filers.ex's committee-page query, moved to build
-- time so the app never reads Parquet).
--
-- Variables set by the caller: sqlite_path, parquet_dir, run_label,
-- zip_sha256, source_cycle, built_at.

INSTALL sqlite;
LOAD sqlite;

ATTACH getvariable('sqlite_path') AS sq (TYPE sqlite);

INSERT INTO sq.filings (filing_id, amend_id, filer_id, filer_naml, form_type, rpt_date,
                        from_date, thru_date, elect_date)
  SELECT c.filing_id, c.amend_id_int, c.filer_id, c.filer_naml, c.form_type,
         strftime(calaccess_parse_date(c.rpt_date), '%Y-%m-%d'),
         strftime(c.from_date_parsed, '%Y-%m-%d'),
         strftime(c.thru_date_parsed, '%Y-%m-%d'),
         strftime(calaccess_parse_date(c.elect_date), '%Y-%m-%d')
  FROM cvr_raw c JOIN cvr_final cf ON cf.stg_id = c.stg_id WHERE cf.bucket = 'loaded'
  ORDER BY c.filing_id, c.amend_id_int;

INSERT INTO sq.contributions (filing_id, amend_id, line_item, tran_id, ctrib_naml, ctrib_namf,
                              ctrib_city, ctrib_st, ctrib_emp, ctrib_occ, form_type, memo_code,
                              tran_type, entity_cd, rcpt_date, amount_cents,
                              unmatched_496_in_period, possible_duplicate_496, has_no_cover_page,
                              date_outside_period, recipient_naml, donor_name)
  SELECT r.filing_id, r.amend_id, r.line_item, r.tran_id, r.ctrib_naml, r.ctrib_namf,
         r.ctrib_city, r.ctrib_st, r.ctrib_emp, r.ctrib_occ, r.form_type, r.memo_code,
         r.tran_type, r.entity_cd, strftime(r.rcpt_date, '%Y-%m-%d'),
         (r.amount * 100)::BIGINT,
         r.unmatched_496_in_period::INTEGER, r.possible_duplicate_496::INTEGER, r.has_no_cover_page::INTEGER,
         r.date_outside_period::INTEGER,
         nullif(trim(cv.filer_naml), ''),
         trim(coalesce(r.ctrib_namf, '') || ' ' || coalesce(r.ctrib_naml, ''))
  FROM rcpt_final r
  LEFT JOIN cvr_raw cv ON cv.filing_id = r.filing_id AND cv.amend_id_int = r.amend_id
  WHERE r.bucket = 'loaded'
  ORDER BY r.filing_id, r.amend_id, r.form_type, r.line_item;

-- Exact-cents check: the BIGINT cast above must not have rounded anything.
SELECT CASE WHEN (SELECT sum(amount) FROM rcpt_final WHERE bucket = 'loaded')
         <> (SELECT sum(amount * 100)::DECIMAL(18, 2) / 100 FROM rcpt_final WHERE bucket = 'loaded')
  THEN error('BUILD HALTED: amount -> cents conversion is not exact') END;

-- Reported totals for each loaded filing's winning amendment (SMRY_CD has
-- its own (FILING_ID, AMEND_ID) per amendment; we keep only the version
-- that won in `filings`). Schedules A and C, lines 1-3 only.
INSERT INTO sq.filing_totals (filing_id, amend_id, schedule, line_item, amount_cents)
  SELECT s.FILING_ID, try_cast(s.AMEND_ID AS INTEGER), trim(s.FORM_TYPE),
         try_cast(s.LINE_ITEM AS INTEGER),
         (try_cast(s.AMOUNT_A AS DECIMAL(18, 2)) * 100)::BIGINT
  FROM read_parquet(getvariable('parquet_dir') || '/smry_cd.parquet') s
  JOIN (SELECT DISTINCT c.filing_id, c.amend_id_int
        FROM cvr_raw c JOIN cvr_final cf ON cf.stg_id = c.stg_id WHERE cf.bucket = 'loaded') f
    ON f.filing_id = s.FILING_ID AND f.amend_id_int = try_cast(s.AMEND_ID AS INTEGER)
  WHERE trim(s.FORM_TYPE) IN ('A', 'C') AND trim(s.LINE_ITEM) IN ('1', '2', '3')
  ORDER BY 1, 2, 3, 4;

INSERT INTO sq.meta (key, value)
  SELECT 'run_label', getvariable('run_label')
  UNION ALL SELECT 'source_cycle', getvariable('source_cycle')
  UNION ALL SELECT 'zip_sha256', getvariable('zip_sha256')
  UNION ALL SELECT 'built_at', getvariable('built_at')
  -- "data as of": the day the Secretary of State generated this export
  -- (the zip's own newest internal file timestamp, read by the build task
  -- before the zip is touched -- see calaccess.build_sqlite.ex). This is
  -- NOT the newest filing we loaded: a filing can sit unprocessed for
  -- weeks before an export picks it up, so the export date and the newest
  -- loaded filing's report date normally differ and neither implies the
  -- other.
  UNION ALL SELECT 'data_as_of', getvariable('export_generated_at')
  -- For comparison only: the newest report date among filings we actually
  -- loaded a gift from. Shown alongside data_as_of so a reader can see the
  -- gap for themselves instead of trusting one date to mean both things.
  UNION ALL SELECT 'newest_loaded_filing_date',
    coalesce((SELECT strftime(max(calaccess_parse_date(c.rpt_date)), '%Y-%m-%d')
              FROM cvr_raw c JOIN cvr_final cf ON cf.stg_id = c.stg_id WHERE cf.bucket = 'loaded'), '')
  UNION ALL SELECT 'rcpt_rows_read', (SELECT count(*) FROM rcpt_raw)::VARCHAR
  UNION ALL SELECT 'rcpt_rows_loaded', coalesce((SELECT n FROM rcpt_summary WHERE bucket = 'loaded'), 0)::VARCHAR
  UNION ALL SELECT 'rcpt_rows_out_of_cycle', coalesce((SELECT n FROM rcpt_summary WHERE bucket = 'out_of_cycle'), 0)::VARCHAR
  UNION ALL SELECT 'rcpt_rows_superseded',
    (coalesce((SELECT n FROM rcpt_summary WHERE bucket = 'superseded_amendment'), 0) +
     coalesce((SELECT n FROM rcpt_summary WHERE bucket = 'superseded_memo_x'), 0) +
     coalesce((SELECT n FROM rcpt_summary WHERE bucket = 'superseded_496_dup'), 0))::VARCHAR
  UNION ALL SELECT 'rcpt_rows_excluded_form_type', coalesce((SELECT n FROM rcpt_summary WHERE bucket = 'excluded_form_type'), 0)::VARCHAR
  UNION ALL SELECT 'rcpt_rows_rejected', coalesce((SELECT n FROM rcpt_summary WHERE bucket = 'rejected'), 0)::VARCHAR
  UNION ALL SELECT 'rcpt_unmatched_496_in_period_count', (SELECT count(*) FROM rcpt_final WHERE unmatched_496_in_period)::VARCHAR
  UNION ALL SELECT 'rcpt_possible_duplicate_496_count', (SELECT count(*) FROM rcpt_final WHERE possible_duplicate_496)::VARCHAR
  UNION ALL SELECT 'rcpt_loaded_by_filing_period', (SELECT count(*) FROM rcpt_final WHERE bucket = 'loaded' AND period_class = 'inside')::VARCHAR
  UNION ALL SELECT 'rcpt_loaded_by_gift_date', (SELECT count(*) FROM rcpt_final WHERE bucket = 'loaded' AND period_class = 'by_gift')::VARCHAR
  UNION ALL SELECT 'rcpt_loaded_date_outside_period', (SELECT count(*) FROM rcpt_final WHERE bucket = 'loaded' AND date_outside_period)::VARCHAR
  UNION ALL SELECT 'rcpt_dropped_by_filing_period', (SELECT count(*) FROM rcpt_final WHERE bucket = 'out_of_cycle' AND period_class = 'outside')::VARCHAR
  UNION ALL SELECT 'cvr_rows_read', (SELECT count(*) FROM cvr_raw)::VARCHAR
  UNION ALL SELECT 'cvr_rows_loaded', coalesce((SELECT n FROM cvr_summary WHERE bucket = 'loaded'), 0)::VARCHAR
  UNION ALL SELECT 'loaded_amount_cents', (SELECT sum(amount * 100)::BIGINT FROM rcpt_final WHERE bucket = 'loaded')::VARCHAR;

SELECT 'RCPT' AS file, bucket, n FROM rcpt_summary
UNION ALL
SELECT 'CVR', bucket, n FROM cvr_summary
ORDER BY 1, 2;
