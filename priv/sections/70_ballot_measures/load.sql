-- Rule (docs/rules.md "Ballot measures"):
--   * Source 'cover': the committee's own Form 460/450/461/465 cover page
--     (CVR_CAMPAIGN_DISCLOSURE_CD BAL_NUM / BAL_NAME / BAL_JURIS /
--     SUP_OPP_CD / ELECT_DATE), winning amendment only, on filings we
--     loaded gifts from. BALLOT_MEASURES_CD cannot be used: 109 rows,
--     elections 2003-2006, none for this cycle.
--   * Source 'cover name': BAL_NUM blank but BAL_NAME starts with
--     "Proposition N" / "Prop N" (statewide only).
--   * Source 'committee name': no cover link for that number, but the
--     committee's own name says "Yes/No/For/Against/Support/Oppose ...
--     Prop(osition) N" (statewide props of this cycle only; a stance word
--     is required, so "Non-Prop 34 Committee" does not match).
--   * Place: STATEWIDE, STATE, CALIFORNIA, STATE OF CALIFORNIA, CA and
--     STATE WIDE are one place. Everything else is compared upper-cased
--     and space-folded, nothing looser.
--   * Statewide grouping: by number alone within the cycle, because the
--     Secretary of State used each proposition number once in 2023-2024
--     (official_titles.csv lists them with their election). Numbers not
--     in that list are never grouped.
--   * Local grouping: number + place + election must all be present.
--   * No totals per measure or side, ever.
CREATE OR REPLACE TEMP TABLE bm_titles AS
  SELECT number::VARCHAR AS number, election::VARCHAR AS election, official_title, guide_url
  FROM read_csv(getvariable('sections_dir') || '/70_ballot_measures/official_titles.csv', header = true, all_varchar = true);

CREATE OR REPLACE MACRO bm_place_key(j) AS (
  CASE WHEN j IS NULL THEN NULL
       WHEN regexp_replace(upper(trim(j)), '\s+', ' ', 'g') IN ('STATEWIDE', 'STATE', 'CALIFORNIA', 'STATE OF CALIFORNIA', 'CA', 'STATE WIDE')
         THEN 'STATEWIDE'
       ELSE regexp_replace(upper(trim(j)), '\s+', ' ', 'g') END);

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
  SELECT filer_id, bal_num, bal_name, bal_juris, sup_opp,
         strftime(elect_date, '%Y-%m-%d') AS elect_date,
         strftime(max(rpt_date), '%Y-%m-%d') AS latest_rpt, count(*) AS filings_n,
         bm_place_key(bal_juris) AS place_key,
         CASE WHEN regexp_matches(coalesce(bal_num, ''), '^[A-Za-z0-9]{1,3}$') THEN 'cover'
              WHEN bal_num IS NULL AND bm_place_key(bal_juris) = 'STATEWIDE'
                   AND regexp_matches(coalesce(bal_name, ''), '(?i)^prop(osition)?\.?\s*#?\s*\d{1,2}\b') THEN 'cover name'
              ELSE 'cover' END AS source,
         CASE WHEN regexp_matches(coalesce(bal_num, ''), '^[A-Za-z0-9]{1,3}$') THEN upper(bal_num)
              WHEN bal_num IS NULL AND bm_place_key(bal_juris) = 'STATEWIDE'
                THEN regexp_extract(bal_name, '(?i)^prop(?:osition)?\.?\s*#?\s*(\d{1,2})\b', 1)
              END AS number
  FROM bm_cvr
  GROUP BY filer_id, bal_num, bal_name, bal_juris, sup_opp, elect_date;

-- Committee-name links: statewide props this cycle named with a stance word,
-- for committees that have gifts and no cover link to that number.
CREATE OR REPLACE TEMP TABLE bm_name_hits AS
  WITH names AS (
    SELECT t.filer_id, t.name,
           regexp_extract_all(upper(t.name), '\b(YES|NO|SUPPORT(?:ING|S)?|OPPOS(?:E|ING|ES)|FOR|AGAINST)\b[\s,:;-]*(?:ON\s+)?PROP(?:OSITION)?S?\.?\s*#?\s*(\d{1,2}(?:\s*(?:,|AND|&)\s*(?:PROP(?:OSITION)?S?\.?\s*)?\d{1,2})*)', 0) AS hits
    FROM sq.committee_totals t WHERE t.gift_count > 0
  ), expl AS (
    SELECT filer_id, name, unnest(hits) AS hit FROM names WHERE len(hits) > 0
  ), parsed AS (
    SELECT filer_id, name, hit,
           regexp_extract(hit, '^(YES|NO|SUPPORT|SUPPORTING|SUPPORTS|OPPOSE|OPPOSING|OPPOSES|FOR|AGAINST)', 1) AS stance,
           unnest(regexp_extract_all(regexp_replace(hit, '^[A-Z]+', ''), '\d{1,2}')) AS number
    FROM expl
  )
  SELECT DISTINCT p.filer_id, p.number,
         CASE WHEN p.stance IN ('YES', 'SUPPORT', 'SUPPORTING', 'SUPPORTS', 'FOR') THEN 'S' ELSE 'O' END AS sup_opp,
         p.name
  FROM parsed p JOIN bm_titles bt ON bt.number = p.number
  WHERE NOT EXISTS (SELECT 1 FROM bm_links l WHERE l.filer_id = p.filer_id AND l.number = p.number AND l.place_key = 'STATEWIDE');

INSERT INTO sq.ballot_measure_links (filer_id, bal_num, bal_name, bal_juris, sup_opp, elect_date, latest_rpt, filings_n,
                                     source, number, place_key, group_key, hard_to_decide)
  SELECT filer_id, bal_num, bal_name, bal_juris, sup_opp, elect_date, latest_rpt, filings_n, source, number, place_key,
         CASE WHEN place_key = 'STATEWIDE' AND number IN (SELECT number FROM bm_titles) THEN 'P|' || number
              WHEN place_key IS NOT NULL AND place_key <> 'STATEWIDE' AND number IS NOT NULL AND elect_date IS NOT NULL
                   AND elect_date >= strftime(getvariable('from_date')::DATE, '%Y-%m-%d')
                THEN 'M|' || number || '|' || place_key || '|' || elect_date
         END AS group_key,
         CASE
           WHEN place_key = 'STATEWIDE' AND number IS NOT NULL AND number NOT IN (SELECT number FROM bm_titles)
             THEN 'statewide number not on the 2023-2024 ballot list'
           WHEN source = 'cover name' THEN 'number read from the measure name, BAL_NUM blank'
           WHEN place_key <> 'STATEWIDE' AND number IS NOT NULL AND elect_date IS NULL
             THEN 'local measure, election blank'
           WHEN number IS NOT NULL AND place_key IS NULL THEN 'number given, place blank'
           WHEN elect_date IS NOT NULL AND elect_date < strftime(getvariable('from_date')::DATE, '%Y-%m-%d')
             THEN 'election date before the cycle'
         END
  FROM bm_links
  UNION ALL
  SELECT filer_id, NULL, name, 'Statewide', sup_opp, NULL, NULL, 0, 'committee name', number, 'STATEWIDE',
         'P|' || number, 'named in the committee name only; no cover-page link'
  FROM bm_name_hits
  ORDER BY filer_id, number;

INSERT INTO sq.measures (group_key, kind, number, place, election, official_title, guide_url, support_n, oppose_n, unstated_n, largest_committee_cents)
  SELECT l.group_key,
         CASE WHEN l.group_key LIKE 'P|%' THEN 'prop' ELSE 'measure' END,
         any_value(l.number),
         CASE WHEN l.group_key LIKE 'P|%' THEN 'Statewide' ELSE mode(l.bal_juris) END,
         coalesce(max(bt.election), max(l.elect_date)),
         max(bt.official_title), max(bt.guide_url),
         count(DISTINCT l.filer_id) FILTER (WHERE l.sup_opp = 'S'),
         count(DISTINCT l.filer_id) FILTER (WHERE l.sup_opp = 'O'),
         count(DISTINCT l.filer_id) FILTER (WHERE l.sup_opp IS NULL OR l.sup_opp NOT IN ('S', 'O')),
         coalesce(max(ct.clean_cents), 0)
  FROM sq.ballot_measure_links l
  LEFT JOIN bm_titles bt ON l.group_key = 'P|' || bt.number
  LEFT JOIN sq.committee_totals ct ON ct.filer_id = l.filer_id
  WHERE l.group_key IS NOT NULL
  GROUP BY l.group_key;
