-- Real rows, checked against the Parquet lake (FILER_LINKS_CD,
-- FILER_TO_FILER_TYPE_CD). See docs/rules.md "Candidates".

INSERT INTO candidates (filer_id, office, party, district, session_id, effect_dt) VALUES
  ('1445896', 'ASSEMBLY', 'REPUBLICAN', '58', '2025', '2025-01-01'),
  ('1401837', 'not reported', 'NO PARTY PREFERENCE', 'not reported', '2021', '2022-03-16'),
  ('1000001', 'JUDGE', 'not reported', '37', '1989', '1990-12-01');

-- Castillo controls one committee (terminated link, session 2023).
INSERT INTO candidate_links (candidate_filer_id, committee_filer_id, session_id, link_type, active, effect_dt, termination_dt) VALUES
  ('1445896', '1457476', '2023', '12011', 0, '2023-01-12', '2025-06-25');

-- La Plante controls two committees across two sessions, both terminated.
INSERT INTO candidate_links (candidate_filer_id, committee_filer_id, session_id, link_type, active, effect_dt, termination_dt) VALUES
  ('1401837', '1421242', '2019', '12011', 0, '2019-01-12', '2020-07-29'),
  ('1401837', '1402496', '2017', '12011', 0, '2017-01-12', '2018-02-15');

-- Ice (1000001) has no candidate_links row at all -- a real candidate with
-- no resolvable committee.

-- ANNA ESPANA (1325100): real candidate with two other names on file
-- besides her current display_name (FILERNAME_CD).
INSERT INTO candidates (filer_id, office, party, district, session_id, effect_dt) VALUES
  ('1325100', 'N/A', 'NON PARTISAN', 'N/A', '2021', '2022-02-04');

INSERT INTO candidate_names (filer_id, name, effect_dt) VALUES
  ('1325100', 'ANA ESPANA', '2022-02-04'),
  ('1325100', 'ANA L. ESPANA', '2022-02-04');

-- ADDIE MILLER: two real, distinct candidate filers on file under the same
-- display_name (same_name rule -- never merged).
INSERT INTO candidates (filer_id, office, party, district, session_id, effect_dt) VALUES
  ('1004722', 'SECRETARY OF STATE', 'N/A', 'N/A', '1995', '1995-06-05'),
  ('1005553', 'STATE SENATE', 'DEMOCRATIC', '20', '1997', '1998-04-04');

-- Candidate committee status + races fixtures (prompt 26, part A): Fiona
-- Ma (1261661) controls committee 1238185, closed 2006-03-22, no filings
-- loaded for 2023-2024. Phil Ting (1343138) controls 4 committees, all
-- closed, including both Assessor-2010 filer ids (1278393, 1316861) --
-- real rows checked against the state's site. No `candidates` row for
-- either: both have a race on file, so the race line takes over and the
-- registration fallback line is never used; adding one here would also
-- perturb the statewide-office fixture used by CalAccess.ExploreTest.
INSERT INTO candidate_links (candidate_filer_id, committee_filer_id, session_id, link_type, active, effect_dt, termination_dt) VALUES
  ('1261661', '1238185', '2005', '12011', 0, '2005-01-01', '2006-03-22'),
  ('1343138', '1393484', '2017', '12011', 0, '2017-01-01', '2019-03-26'),
  ('1343138', '1278393', '2009', '12011', 0, '2009-01-01', '2013-12-23'),
  ('1343138', '1316861', '2011', '12011', 0, '2011-01-01', '2013-12-23'),
  ('1343138', '1444108', '2021', '12011', 0, '2021-01-01', '2026-09-11');

-- Real Form 501 rows, checked against the state's site (prompt 26):
-- Ma has 2 of her 9 real races loaded here, Castillo all 3 of hers.
INSERT INTO candidate_races (filer_id, filing_id, amend_id, office, district, election_year, election_type, accept_limits, executed_dt) VALUES
  ('1261661', '9000001', 0, 'LIEUTENANT GOVERNOR', NULL, '2026', 'PRIMARY', 'Y', '2023-01-04'),
  ('1261661', '9000002', 0, 'TREASURER', NULL, '2022', 'PRIMARY', 'Y', '2018-11-15'),
  ('1445896', '9000003', 0, 'ASSEMBLY', '58', '2022', 'PRIMARY', 'N', '2022-03-05'),
  ('1445896', '9000004', 1, 'ASSEMBLY', '58', '2024', 'PRIMARY', 'Y', '2023-12-04'),
  ('1445896', '9000005', 0, 'ASSEMBLY', '58', '2026', 'PRIMARY', 'Y', '2024-12-06');
