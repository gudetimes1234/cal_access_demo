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
