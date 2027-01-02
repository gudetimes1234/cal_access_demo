-- Rule (docs/rules.md, "Candidates"). Neither source table has amendments.

-- ===================== candidates: office/party/district =====================
-- FILER_TO_FILER_TYPE_CD has a row for 100% of CANDIDATE/OFFICEHOLDER
-- filers (RACE filled on all of them too); F501_502_CD only covers 36.9%
-- and carries address/phone/email columns we never load. Newest EFFECT_DT
-- row per filer wins, same pattern as FILERNAME_CD. Decoded via
-- LOOKUP_CODES_CD (RACE=30000, PARTY_CD=16000, DISTRICT_CD=17000); missing
-- codes show 'not reported', never a blank or zero.
CREATE OR REPLACE TEMP TABLE lookup AS
SELECT trim(CODE_TYPE) AS code_type, trim(CODE_ID) AS code_id, trim(CODE_DESC) AS code_desc
FROM read_parquet(getvariable('parquet_dir') || '/lookup_codes_cd.parquet');

CREATE OR REPLACE TEMP TABLE fft_latest AS
SELECT filer_id, race, party_cd, district_cd, session_id, effect_dt
FROM (
  SELECT trim(FILER_ID) AS filer_id,
         nullif(trim(RACE), '') AS race,
         nullif(trim(PARTY_CD), '') AS party_cd,
         nullif(trim(DISTRICT_CD), '') AS district_cd,
         nullif(trim(SESSION_ID), '') AS session_id,
         strftime(calaccess_parse_date(EFFECT_DT), '%Y-%m-%d') AS effect_dt,
         row_number() OVER (
           PARTITION BY trim(FILER_ID)
           ORDER BY calaccess_parse_date(EFFECT_DT) DESC NULLS LAST
         ) AS rn
  FROM read_parquet(getvariable('parquet_dir') || '/filer_to_filer_type_cd.parquet')
  WHERE trim(FILER_ID) <> '' AND FILER_ID IS NOT NULL
)
WHERE rn = 1;

INSERT INTO sq.candidates (filer_id, office, party, district, session_id, effect_dt)
SELECT f.filer_id,
       coalesce(lo.code_desc, 'not reported'),
       coalesce(lp.code_desc, 'not reported'),
       coalesce(ld.code_desc, 'not reported'),
       f.session_id,
       f.effect_dt
FROM fft_latest f
JOIN sq.filers c ON c.filer_id = f.filer_id AND c.filer_type = 'CANDIDATE/OFFICEHOLDER'
LEFT JOIN lookup lo ON lo.code_type = '30000' AND lo.code_id = f.race
LEFT JOIN lookup lp ON lp.code_type = '16000' AND lp.code_id = f.party_cd
LEFT JOIN lookup ld ON ld.code_type = '17000' AND ld.code_id = f.district_cd
ORDER BY f.filer_id;

-- ===================== candidate_names: FILERNAME_CD =====================
-- Every distinct name a CANDIDATE/OFFICEHOLDER filer has been on file
-- under, other than the one filers.display_name already shows (compared
-- upper/trim so case/whitespace don't create false "other" names).
INSERT INTO sq.candidate_names (filer_id, name, effect_dt)
SELECT DISTINCT fn.filer_id, fn.name, fn.effect_dt
FROM (
  SELECT trim(FILER_ID) AS filer_id,
         trim(coalesce(NAMF, '') || ' ' || coalesce(NAML, '')) AS name,
         strftime(calaccess_parse_date(EFFECT_DT), '%Y-%m-%d') AS effect_dt
  FROM read_parquet(getvariable('parquet_dir') || '/filername_cd.parquet')
  WHERE FILER_TYPE = 'CANDIDATE/OFFICEHOLDER'
) fn
JOIN sq.filers c ON c.filer_id = fn.filer_id AND c.filer_type = 'CANDIDATE/OFFICEHOLDER'
WHERE fn.name <> ''
  AND upper(trim(fn.name)) <> upper(trim(c.display_name))
ORDER BY 1, 3;

-- ===================== candidate_links: FILER_LINKS_CD =====================
-- abs(LINK_TYPE) = 12011 ("candidate controls this committee" / its mirror
-- "controlling candidate"). Direction is resolved by filer_type, not A/B
-- position (docs/rules.md): whichever side is CANDIDATE/OFFICEHOLDER is the
-- candidate, the other side the committee. Rows where that isn't exactly
-- one side (both/neither/unresolved) are left out.
CREATE OR REPLACE TEMP TABLE links_raw AS
SELECT trim(FILER_ID_A) AS a, trim(FILER_ID_B) AS b,
       nullif(trim(SESSION_ID), '') AS session_id,
       trim(LINK_TYPE) AS link_type,
       strftime(calaccess_parse_date(EFFECT_DT), '%Y-%m-%d') AS effect_dt,
       strftime(calaccess_parse_date(TERMINATION_DT), '%Y-%m-%d') AS termination_dt
FROM read_parquet(getvariable('parquet_dir') || '/filer_links_cd.parquet')
WHERE abs(try_cast(LINK_TYPE AS INTEGER)) = 12011
  AND trim(FILER_ID_A) <> '' AND trim(FILER_ID_B) <> '';

CREATE OR REPLACE TEMP TABLE links_resolved AS
SELECT l.*,
  coalesce((SELECT x.filer_id FROM sq.filer_xrefs x WHERE x.xref_id = l.a), l.a) AS a_res,
  coalesce((SELECT x.filer_id FROM sq.filer_xrefs x WHERE x.xref_id = l.b), l.b) AS b_res
FROM links_raw l;

CREATE OR REPLACE TEMP TABLE links_typed AS
SELECT l.*, fa.filer_type AS a_type, fb.filer_type AS b_type
FROM links_resolved l
LEFT JOIN sq.filers fa ON fa.filer_id = l.a_res
LEFT JOIN sq.filers fb ON fb.filer_id = l.b_res;

INSERT INTO sq.candidate_links (candidate_filer_id, committee_filer_id, session_id, link_type, active, effect_dt, termination_dt)
SELECT
  CASE WHEN a_type = 'CANDIDATE/OFFICEHOLDER' THEN a_res ELSE b_res END,
  CASE WHEN a_type = 'CANDIDATE/OFFICEHOLDER' THEN b_res ELSE a_res END,
  session_id, link_type,
  CASE WHEN termination_dt IS NULL THEN 1 ELSE 0 END,
  effect_dt, termination_dt
FROM links_typed
WHERE (a_type = 'CANDIDATE/OFFICEHOLDER' AND b_type IS NOT NULL AND b_type <> 'CANDIDATE/OFFICEHOLDER')
   OR (b_type = 'CANDIDATE/OFFICEHOLDER' AND a_type IS NOT NULL AND a_type <> 'CANDIDATE/OFFICEHOLDER')
ORDER BY 1, 2;

-- ===================== candidate_races: Form 501 statements =====================
-- Rule (docs/rules.md, "Candidate races"): F501_502_CD has one row per
-- amendment; the highest AMEND_ID of a FILING_ID wins (same as every other
-- filing table here). FILER_ID is resolved through filer_xrefs like all
-- filer ids. Codes decode through LOOKUP_CODES_CD; a code with no lookup row
-- falls back to the description typed on the form (OFFIC_DSCR) or NULL.
CREATE OR REPLACE TEMP TABLE f501 AS
SELECT trim(FILING_ID) AS filing_id, try_cast(AMEND_ID AS INTEGER) AS amend_id,
       trim(FILER_ID) AS raw_filer_id, trim(OFFICE_CD) AS office_cd, nullif(trim(OFFIC_DSCR), '') AS offic_dscr,
       trim(DISTRICT_CD) AS district_cd, nullif(trim(YR_OF_ELEC), '') AS election_year,
       trim(ELEC_TYPE) AS elec_type, nullif(upper(trim(ACCEPT_LIMIT_YN)), '') AS accept_limits,
       try_strptime(trim(EXECUTE_DT), '%m/%d/%Y %I:%M:%S %p')::DATE AS executed_dt
FROM read_parquet(getvariable('parquet_dir') || '/f501_502_cd.parquet')
WHERE trim(FORM_TYPE) = 'F501' AND nullif(trim(FILER_ID), '') IS NOT NULL;

INSERT INTO sq.candidate_races (filer_id, filing_id, amend_id, office, district, election_year, election_type, accept_limits, executed_dt)
SELECT coalesce((SELECT x.filer_id FROM sq.filer_xrefs x WHERE x.xref_id = f.raw_filer_id), f.raw_filer_id),
       f.filing_id, f.amend_id,
       coalesce((SELECT code_desc FROM lookup WHERE code_type = '30000' AND code_id = f.office_cd), f.offic_dscr),
       (SELECT code_desc FROM lookup WHERE code_type = '17000' AND code_id = f.district_cd),
       f.election_year,
       (SELECT code_desc FROM lookup WHERE code_type = '3000' AND code_id = f.elec_type),
       CASE WHEN f.accept_limits IN ('Y', 'N') THEN f.accept_limits END,
       strftime(f.executed_dt, '%Y-%m-%d')
FROM f501 f
WHERE f.amend_id = (SELECT max(g.amend_id) FROM f501 g WHERE g.filing_id = f.filing_id)
ORDER BY 1, f.election_year, f.executed_dt;
