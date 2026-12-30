-- Classify the Parquet-staged RCPT_CD/CVR_CAMPAIGN_DISCLOSURE_CD rows using
-- the SAME counting rules as the main Postgres ingest
-- (lib/cal_access/ingest/rules.ex, lib/cal_access/ingest/classify.ex), and
-- write only the `loaded` rows into the new Postgres database's
-- filings/contributions tables, plus a per-run summary into ingest_runs
-- and classification-time rejects into rejected_rows (never with the raw
-- line, per the Never-rule).
--
-- Rule-to-file map (so a reviewer can check this against the source of
-- truth without re-deriving it):
--   * Amendment resolution, winner = MAX(amend_id) over ALL staged rows of
--     a filing (every form_type/date), BEFORE any other filter
--     -> classify.ex statement_a! (the `winner` CTE), plan Decision 4.
--   * FORM_TYPE 'I'/'F401A' excluded; 'A'/'C' counted
--     -> classify.ex statement_a! `y` CTE; rules.ex rcpt_buckets/0.
--   * MEMO_CODE 'X' -> superseded_memo_x; '0' or NULL counts normally
--     -> classify.ex statement_a! `y` CTE.
--   * F496P3 four-way covered/matched decision
--     -> rules.ex classify_496/2; classify.ex statement_b1 (the period
--     `periods`/`covered` CTEs and the name+amount+date `matched` CTE).
--   * Unique key (run, filing_id, amend_id, form_type, line_item)
--     -> plan Decision 1; enforced here by Postgres's own unique index
--     (00_schema.sql) -- a collision at INSERT time halts this script
--     with Postgres's own "Key (...) already exists" error, which already
--     names the colliding row, never logged as a silent reject.
--   * Balanced-bucket invariant, per file
--     -> plan Decision 15; rules.ex rcpt_buckets/0, cvr_buckets/0.
--
-- NOTE on a latent gap this mirrors exactly, not papers over: the real
-- classify.ex statement_a! CASE has no final ELSE and leaves `bucket`
-- NULL for a row whose MEMO_CODE is some non-blank, non-'X', non-'0'
-- value, or whose FORM_TYPE is outside {A,C,F496P3,I,F401A}. Zero real
-- 2023-2024 rows hit either case (Verified section of the plan: MEMO_CODE
-- is only ever blank/'X'/'0'; FORM_TYPE only ever A/F496P3/C/I/F401A in
-- this cycle), so this SQL reproduces the same NULL-bucket behavior
-- instead of inventing a reject bucket that doesn't exist in rules.ex --
-- if it is ever hit, the invariant check below (which sums only the
-- named buckets from rules.ex) will not balance and will halt, exactly
-- as it would in the Postgres pipeline.
--
-- Variables set by the caller: parquet_dir, run_label, from_date, to_date,
-- pg_conninfo, zip_sha256, source_cycle.

SET memory_limit = '2GB';
SET threads = 2;

INSTALL postgres;
LOAD postgres;

-- RCPT_DATE/FROM_DATE/THRU_DATE/etc values are actually
-- "M/D/YYYY 12:00:00 AM" (a fixed, meaningless time-of-day suffix), which
-- is why this mirrors the real parse_date Postgres function
-- (calaccess_parse_date in
-- priv/repo/migrations/20261230032745_add_ingest_classification.exs):
-- only the leading M/D/YYYY matters, and a trailing space or end-of-string
-- after the year is required (not full-string anchoring) so the time
-- suffix doesn't make the row reject.
CREATE OR REPLACE MACRO calaccess_parse_date(s) AS (
  CASE WHEN regexp_matches(trim(s), '^\d{1,2}/\d{1,2}/\d{4}(\s|$)')
    THEN try_strptime(regexp_extract(trim(s), '^(\d{1,2}/\d{1,2}/\d{4})', 1), '%-m/%-d/%Y')::DATE
  END
);

CREATE OR REPLACE MACRO calaccess_parse_amount(s) AS (
  CASE WHEN regexp_matches(trim(s), '^-?(\d+\.?\d*|\.\d+)$')
    THEN try_cast(trim(s) AS DECIMAL(18, 2))
  END
);

ATTACH IF NOT EXISTS getvariable('pg_conninfo') AS pg (TYPE postgres);

CALL postgres_execute('pg',
  'INSERT INTO ingest_runs (run_label, source_cycle, zip_sha256, status) VALUES (' ||
  '''' || getvariable('run_label') || ''', ''' || getvariable('source_cycle') || ''', ''' ||
  getvariable('zip_sha256') || ''', ''running'')');

-- ===================== Read staged Parquet =====================

CREATE OR REPLACE TEMP TABLE rcpt_raw AS
  SELECT row_number() OVER () AS stg_id, *,
         try_cast(amend_id AS INTEGER) AS amend_id_int,
         calaccess_parse_date(rcpt_date) AS rcpt_date_parsed,
         calaccess_parse_amount(amount) AS amount_parsed,
         lower(trim(coalesce(ctrib_naml, ''))) || '|' || lower(trim(coalesce(ctrib_namf, ''))) AS name_key
  FROM read_parquet(getvariable('parquet_dir') || '/rcpt_cd.parquet');

CREATE OR REPLACE TEMP TABLE cvr_raw AS
  SELECT row_number() OVER () AS stg_id, *,
         try_cast(amend_id AS INTEGER) AS amend_id_int,
         calaccess_parse_date(from_date) AS from_date_parsed,
         calaccess_parse_date(thru_date) AS thru_date_parsed
  FROM read_parquet(getvariable('parquet_dir') || '/cvr_campaign_disclosure_cd.parquet');

-- ===================== Amendment resolution (Decision 4) =====================
-- Winner = MAX(amend_id) over ALL of a filing's staged RCPT rows, computed
-- before any cycle/form_type/memo_code filter -- classify.ex statement_a!.

CREATE OR REPLACE TEMP TABLE rcpt_winner AS
  SELECT filing_id, max(amend_id_int) AS winning_amend_id
  FROM rcpt_raw
  GROUP BY filing_id;

-- Duplicate (filing_id, amend_id) cover rows would make amendment
-- resolution ambiguous for the CVR side -- classify.ex
-- precheck_duplicate_cover!/1.
CREATE OR REPLACE TEMP TABLE cvr_dup_covers AS
  SELECT filing_id, amend_id_int, count(*) AS n
  FROM cvr_raw GROUP BY 1, 2 HAVING count(*) > 1;

SELECT CASE WHEN (SELECT count(*) FROM cvr_dup_covers) > 0
  THEN error('INGEST HALTED (run ' || getvariable('run_label') ||
             '): duplicate (filing_id, amend_id) cover rows in stg_cvr. ' ||
             (SELECT string_agg('filing_id=' || filing_id || ' amend_id=' || amend_id_int ||
                                 ' appears ' || n || ' times', '; ') FROM cvr_dup_covers))
  END;

-- ===================== RCPT classification (Decision 3) =====================

CREATE OR REPLACE TEMP TABLE rcpt_classified AS
  SELECT r.*,
    cv.filer_id AS cover_filer_id,
    (cv.filing_id IS NULL) AS has_no_cover_page,
    CASE
      WHEN r.amend_id_int <> w.winning_amend_id THEN 'superseded_amendment'
      WHEN r.rcpt_date_parsed IS NULL THEN 'rejected'
      WHEN r.rcpt_date_parsed NOT BETWEEN getvariable('from_date')::DATE AND getvariable('to_date')::DATE
        THEN 'out_of_cycle'
      WHEN r.form_type IN ('I', 'F401A') THEN 'excluded_form_type'
      WHEN r.memo_code = 'X' THEN 'superseded_memo_x'
      WHEN r.memo_code IS NOT NULL AND r.memo_code <> '0' THEN NULL -- latent gap, see header note
      WHEN r.amount_parsed IS NULL THEN 'rejected'
      WHEN r.form_type IN ('A', 'C') THEN 'loaded'
      WHEN r.form_type = 'F496P3' THEN 'pending_496'
      ELSE NULL -- latent gap, see header note
    END AS bucket
  FROM rcpt_raw r
  JOIN rcpt_winner w ON w.filing_id = r.filing_id
  LEFT JOIN (SELECT filing_id, amend_id_int AS amend_id, filer_id FROM cvr_raw) cv
    ON cv.filing_id = w.filing_id AND cv.amend_id = w.winning_amend_id;

-- F496P3 four-way period/match check (rules.ex classify_496/2,
-- classify.ex statement_b1).
CREATE OR REPLACE TEMP TABLE f460_periods_latest AS
  SELECT filer_id, from_date_parsed, thru_date_parsed FROM (
    SELECT filer_id, from_date_parsed, thru_date_parsed,
           row_number() OVER (PARTITION BY filing_id ORDER BY amend_id_int DESC) AS rn
    FROM cvr_raw WHERE trim(form_type) = 'F460'
  ) WHERE rn = 1;

CREATE OR REPLACE TEMP TABLE rcpt_496_decided AS
  SELECT c.stg_id,
    EXISTS (
      SELECT 1 FROM f460_periods_latest p
      WHERE p.filer_id = c.cover_filer_id AND p.from_date_parsed IS NOT NULL AND p.thru_date_parsed IS NOT NULL
        AND c.rcpt_date_parsed BETWEEN p.from_date_parsed AND p.thru_date_parsed
    ) AS covered,
    EXISTS (
      SELECT 1 FROM rcpt_classified m
      WHERE m.bucket = 'loaded' AND m.form_type IN ('A', 'C')
        AND m.cover_filer_id = c.cover_filer_id AND m.name_key = c.name_key
        AND m.amount_parsed = c.amount_parsed AND m.rcpt_date_parsed = c.rcpt_date_parsed
    ) AS matched
  FROM rcpt_classified c
  WHERE c.bucket = 'pending_496' AND c.cover_filer_id IS NOT NULL;

-- Resolve pending_496 rows via classify_496/2's four outcomes. A
-- pending_496 row with no filer_id (orphan cover) has no period/match
-- evidence to decide on; it falls through classify_496(false,false) in
-- practice (no F460 can be found without a filer_id), so it's loaded
-- plain -- matches rules.ex classify_496(false, false).
CREATE OR REPLACE TEMP TABLE rcpt_final AS
  SELECT rc.stg_id, rc.filing_id, rc.amend_id_int AS amend_id, rc.line_item, rc.tran_id,
    rc.ctrib_naml, rc.ctrib_namf, rc.ctrib_city, rc.ctrib_st, rc.ctrib_emp, rc.ctrib_occ,
    rc.form_type, rc.memo_code, rc.tran_type, rc.entity_cd, rc.rcpt_date_parsed AS rcpt_date,
    rc.amount_parsed AS amount, rc.has_no_cover_page,
    CASE
      WHEN rc.bucket <> 'pending_496' THEN rc.bucket
      WHEN d.covered AND d.matched THEN 'superseded_496_dup'
      ELSE 'loaded'
    END AS bucket,
    coalesce(rc.bucket = 'pending_496' AND d.covered AND NOT d.matched, false) AS unmatched_496_in_period,
    coalesce(rc.bucket = 'pending_496' AND NOT coalesce(d.covered, false) AND coalesce(d.matched, false), false)
      AS possible_duplicate_496,
    CASE WHEN rc.bucket = 'rejected' AND rc.rcpt_date_parsed IS NULL THEN 'RCPT_DATE'
         WHEN rc.bucket = 'rejected' THEN 'AMOUNT' END AS reject_column
  FROM rcpt_classified rc
  LEFT JOIN rcpt_496_decided d ON d.stg_id = rc.stg_id;

-- ===================== Invariant check (RCPT) -- plan Decision 15 =====================
-- Sum ONLY the named buckets from rules.ex rcpt_buckets/0. A row with a
-- NULL bucket (the latent gap above) is deliberately excluded from this
-- sum, so it shows up as a mismatch and halts the run -- never silently
-- absorbed into a catch-all.

SELECT CASE WHEN (
    SELECT coalesce(sum(n), 0) FROM (SELECT bucket, count(*) AS n FROM rcpt_final GROUP BY bucket)
    WHERE bucket IN ('loaded', 'out_of_cycle', 'superseded_amendment', 'superseded_memo_x',
                      'superseded_496_dup', 'excluded_form_type', 'rejected')
  ) <> (SELECT count(*) FROM rcpt_raw)
  THEN error('INGEST HALTED (run ' || getvariable('run_label') ||
             '): RCPT per-file invariant does not balance. rows_read=' ||
             (SELECT count(*) FROM rcpt_raw)::VARCHAR || ' but named buckets sum to ' ||
             (SELECT coalesce(sum(n), 0)::VARCHAR FROM
                (SELECT bucket, count(*) AS n FROM rcpt_final GROUP BY bucket)
                WHERE bucket IN ('loaded', 'out_of_cycle', 'superseded_amendment', 'superseded_memo_x',
                                  'superseded_496_dup', 'excluded_form_type', 'rejected')))
  END;

-- ===================== CVR classification -- plan item 12 =====================

CREATE OR REPLACE TEMP TABLE cvr_final AS
  WITH loaded_versions AS (
    SELECT DISTINCT filing_id, amend_id FROM rcpt_final WHERE bucket = 'loaded'
  )
  SELECT c.stg_id, c.filing_id, c.amend_id_int AS amend_id,
    CASE
      WHEN w.winning_amend_id IS NULL THEN 'not_needed'
      WHEN c.amend_id_int <> w.winning_amend_id THEN 'superseded'
      WHEN lv.filing_id IS NOT NULL THEN 'loaded'
      ELSE 'not_needed'
    END AS bucket
  FROM cvr_raw c
  LEFT JOIN rcpt_winner w ON w.filing_id = c.filing_id
  LEFT JOIN loaded_versions lv ON lv.filing_id = c.filing_id AND lv.amend_id = c.amend_id_int;

SELECT CASE WHEN (
    SELECT coalesce(sum(n), 0) FROM (SELECT bucket, count(*) AS n FROM cvr_final GROUP BY bucket)
    WHERE bucket IN ('loaded', 'not_needed', 'superseded')
  ) <> (SELECT count(*) FROM cvr_raw)
  THEN error('INGEST HALTED (run ' || getvariable('run_label') || '): CVR per-file invariant does not balance')
  END;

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

-- ===================== Summary counts =====================

CREATE OR REPLACE TEMP TABLE rcpt_summary AS
  SELECT bucket, count(*) AS n FROM rcpt_final GROUP BY bucket;

CREATE OR REPLACE TEMP TABLE cvr_summary AS
  SELECT bucket, count(*) AS n FROM cvr_final GROUP BY bucket;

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
