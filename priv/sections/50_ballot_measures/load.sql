-- Rule (docs/rules.md "Ballot measures"):
--   * Source: the committee's own Form 460/450/461/465 cover page
--     (CVR_CAMPAIGN_DISCLOSURE_CD BAL_NUM / BAL_NAME / BAL_JURIS /
--     SUP_OPP_CD / ELECT_DATE), winning amendment only, restricted to
--     filings we loaded gifts from (sq.filings), so every committee shown
--     has a page. BALLOT_MEASURES_CD cannot be used: it holds 109 rows,
--     elections 2003-2006, none for this cycle.
--   * Amendments: the winning cover page is the one sq.filings holds
--     (max AMEND_ID over the filing's RCPT rows), same rule as gifts.
--   * Grouping: only when number, place and election all clearly match
--     (group_key). Number must be 1-3 letters or digits once trimmed;
--     place is compared case- and space-folded, nothing else; election
--     must be present. Never by number alone; never by name similarity.
--   * No totals per measure, ever.
CREATE OR REPLACE TEMP TABLE bm_cvr AS
  SELECT c.filing_id, try_cast(c.amend_id AS INTEGER) AS amend_id,
         f.filer_id,
         nullif(trim(c.bal_num), '') AS bal_num,
         nullif(trim(c.bal_name), '') AS bal_name,
         nullif(trim(c.bal_juris), '') AS bal_juris,
         nullif(upper(trim(c.sup_opp_cd)), '') AS sup_opp,
         calaccess_parse_date(c.elect_date) AS elect_date,
         calaccess_parse_date(c.rpt_date) AS rpt_date
  FROM read_parquet(getvariable('parquet_dir') || '/cvr_campaign_disclosure_cd.parquet') c
  JOIN sq.filings f ON f.filing_id = c.filing_id AND f.amend_id = try_cast(c.amend_id AS INTEGER)
  WHERE nullif(trim(c.bal_name), '') IS NOT NULL OR nullif(trim(c.bal_num), '') IS NOT NULL;

CREATE OR REPLACE TEMP TABLE bm_links AS
  SELECT filer_id, bal_num, bal_name, bal_juris, sup_opp, elect_date,
         max(rpt_date) AS latest_rpt, count(*) AS filings_n
  FROM bm_cvr
  GROUP BY filer_id, bal_num, bal_name, bal_juris, sup_opp, elect_date;

INSERT INTO sq.ballot_measure_links (filer_id, bal_num, bal_name, bal_juris, sup_opp, elect_date,
                                     latest_rpt, filings_n, group_key, hard_to_decide)
  SELECT filer_id, bal_num, bal_name, bal_juris, sup_opp,
         strftime(elect_date, '%Y-%m-%d'), strftime(latest_rpt, '%Y-%m-%d'), filings_n,
         CASE WHEN regexp_matches(coalesce(bal_num, ''), '^[A-Za-z0-9]{1,3}$')
               AND bal_juris IS NOT NULL AND elect_date IS NOT NULL
               AND elect_date >= getvariable('from_date')::DATE
              THEN upper(bal_num) || '|' || regexp_replace(upper(bal_juris), '\s+', ' ', 'g') || '|' || strftime(elect_date, '%Y-%m-%d')
         END,
         CASE
           WHEN regexp_matches(coalesce(bal_num, ''), '^[A-Za-z0-9]{1,3}$') AND bal_juris IS NOT NULL AND elect_date IS NULL
             THEN 'number and place given, election blank'
           WHEN regexp_matches(coalesce(bal_num, ''), '^[A-Za-z0-9]{1,3}$') AND bal_juris IS NULL AND elect_date IS NOT NULL
             THEN 'number and election given, place blank'
           WHEN bal_num IS NULL AND regexp_matches(coalesce(bal_name, ''), '(?i)^(prop(osition)?|measure)\s*[A-Za-z0-9]{1,3}\b')
             THEN 'number only inside the name'
           WHEN elect_date IS NOT NULL AND elect_date < getvariable('from_date')::DATE
             THEN 'election date before the cycle'
           WHEN bal_juris IS NOT NULL AND regexp_matches(upper(bal_juris), '^(STATE|CALIFORNIA|STATE OF CALIFORNIA|CA)$')
             THEN 'place is a statewide synonym, not "Statewide"'
         END
  FROM bm_links
  ORDER BY filer_id, bal_num, bal_name;
