-- Rule (docs/rules.md, "Filing history"): source is FILER_FILINGS_CD, the
-- one per-filer filing index with a per-filing amendment number
-- (FILING_SEQUENCE: 0 = original, 1.. = amendments -- checked against
-- filing 2827541/filer 1457476, sequence 0 and 1, which match the
-- cover-page AMEND_ID on CVR_CAMPAIGN_DISCLOSURE_CD 1:1).
--
-- Excluded: STMNT_TYPE 10005 ('LOG') / 10006 ('LOG/AMENDMENT') rows.
-- These are internal index entries, not filings a visitor would see: of
-- 838,583 such rows, only 72 have any matching row in
-- CVR_CAMPAIGN_DISCLOSURE_CD at all (checked against the full lake). They
-- are not loaded; nothing is hidden that has real content, only
-- bookkeeping rows with none.
--
-- All years were tried first (docs/decisions.md): the full table + its two
-- indexes measured 238.9 MB, over the 150 MB budget, so this falls back to
-- filings whose FILING_DATE is 2015-01-01 or later (871,993 of 2,127,867
-- rows -- the page says "filings since 2015; older ones on
-- cal-access.sos.ca.gov"). `is_latest` is still computed over EVERY
-- amendment of a filing, pre-2015 ones included, so a post-2015 amendment
-- of a filing whose original predates 2015 is never wrongly marked latest.
INSERT INTO sq.filing_history_entries
  (filer_id, filing_id, amend_id, form_id, period_id, rpt_start, rpt_end, rpt_date, filing_date, is_latest)
SELECT filer_id, filing_id, amend_id, form_id, period_id, rpt_start, rpt_end, rpt_date, filing_date, is_latest
FROM (
  SELECT filer_id, filing_id, amend_id, form_id, period_id, rpt_start, rpt_end, rpt_date, filing_date,
         CASE WHEN amend_id = max(amend_id) OVER (PARTITION BY filing_id) THEN 1 ELSE 0 END AS is_latest
  FROM (
    SELECT trim(FILER_ID) AS filer_id,
           trim(FILING_ID) AS filing_id,
           try_cast(trim(FILING_SEQUENCE) AS INTEGER) AS amend_id,
           nullif(trim(FORM_ID), '') AS form_id,
           nullif(trim(PERIOD_ID), '') AS period_id,
           strftime(calaccess_parse_date(RPT_START), '%Y-%m-%d') AS rpt_start,
           strftime(calaccess_parse_date(RPT_END), '%Y-%m-%d') AS rpt_end,
           strftime(calaccess_parse_date(RPT_DATE), '%Y-%m-%d') AS rpt_date,
           strftime(calaccess_parse_date(FILING_DATE), '%Y-%m-%d') AS filing_date
    FROM read_parquet(getvariable('parquet_dir') || '/filer_filings_cd.parquet')
    WHERE trim(FILER_ID) <> '' AND FILER_ID IS NOT NULL
      AND trim(FILING_ID) <> '' AND FILING_ID IS NOT NULL
      AND trim(STMNT_TYPE) NOT IN ('10005', '10006')
  )
  WHERE amend_id IS NOT NULL
)
WHERE filing_date >= '2015-01-01'
ORDER BY filer_id, filing_date DESC;
