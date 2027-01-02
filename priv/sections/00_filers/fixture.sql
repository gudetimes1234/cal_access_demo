INSERT INTO filers (filer_id, filer_type, status, naml, namf, display_name, effect_dt, name_rows) VALUES
  ('1457476', 'RECIPIENT COMMITTEE', 'TERMINATED', 'CASTILLO FOR ASSEMBLY 2024; LETICIA', NULL, 'CASTILLO FOR ASSEMBLY 2024; LETICIA', '2025-09-05', 1),
  ('9999999', 'RECIPIENT COMMITTEE', 'ACTIVE', 'FIXTURE LATE COMMITTEE', NULL, 'FIXTURE LATE COMMITTEE', '2024-01-01', 1),
  ('1445896', 'CANDIDATE/OFFICEHOLDER', 'ACTIVE', 'CASTILLO', 'LETICIA', 'LETICIA CASTILLO', '2023-01-12', 1);
INSERT INTO filer_xrefs (xref_id, filer_id) VALUES ('741436', '1018337');
INSERT INTO filers (filer_id, filer_type, status, naml, display_name, effect_dt, name_rows) VALUES
  ('1018337', 'RECIPIENT COMMITTEE', 'ACTIVE', 'Dairy Institute of California PAC', 'Dairy Institute of California PAC', '2001-01-01', 1);
-- Candidates section fixtures: a candidate with two committees (ROGER A.
-- LA PLANTE, real FILER_LINKS_CD rows) and a candidate with none (ICE, G.
-- BROOKS -- real filer, no FILER_LINKS_CD row either direction).
INSERT INTO filers (filer_id, filer_type, status, naml, namf, display_name, effect_dt, name_rows) VALUES
  ('1401837', 'CANDIDATE/OFFICEHOLDER', 'ACTIVE', 'LA PLANTE', 'ROGER A.', 'ROGER A. LA PLANTE', '2019-09-09', 1),
  ('1000001', 'CANDIDATE/OFFICEHOLDER', 'ACTIVE', 'ICE', 'G. BROOKS', 'G. BROOKS ICE', '1990-12-01', 1);
INSERT INTO filers (filer_id, filer_type, status, naml, display_name, effect_dt, name_rows) VALUES
  ('1421242', 'RECIPIENT COMMITTEE', 'TERMINATED', 'LA PLANTE FOR ASSEMBLY 2020', 'LA PLANTE FOR ASSEMBLY 2020', '2020-07-29', 1),
  ('1402496', 'RECIPIENT COMMITTEE', 'TERMINATED', 'LA PLANTE FOR STATE ASSEMBLY 2018, FRIENDS OF ROGER', 'LA PLANTE FOR STATE ASSEMBLY 2018, FRIENDS OF ROGER', '2018-02-15', 1);
-- Candidate page fixtures (prompt 25 part B): a candidate with other
-- names on file (ANNA ESPANA) and two real, distinct candidates sharing
-- the same display_name (ADDIE MILLER, ADDIE MILLER).
INSERT INTO filers (filer_id, filer_type, status, naml, namf, display_name, effect_dt, name_rows) VALUES
  ('1325100', 'CANDIDATE/OFFICEHOLDER', 'ACTIVE', 'ESPANA', 'ANNA', 'ANNA ESPANA', '2022-02-04', 12),
  ('1004722', 'CANDIDATE/OFFICEHOLDER', 'TERMINATED', 'MILLER', 'ADDIE', 'ADDIE MILLER', '1995-06-05', 1),
  ('1005553', 'CANDIDATE/OFFICEHOLDER', 'TERMINATED', 'MILLER', 'ADDIE', 'ADDIE MILLER', '1998-04-04', 1);
