-- Real cover-page rows (CVR_CAMPAIGN_DISCLOSURE_CD) on filings we load.
-- Two committees that clearly match on number, place and election (both
-- Prop 36, Statewide, 2024-11-05), one with the election blank (goes to
-- "Other measures", flagged hard to decide), one local measure.
INSERT INTO filers (filer_id, filer_type, status, naml, display_name, effect_dt, name_rows) VALUES
  ('1473129', 'RECIPIENT COMMITTEE', 'ACTIVE', 'CALIFORNIANS FOR SAFER COMMUNITIES, YES ON PROP 36', 'CALIFORNIANS FOR SAFER COMMUNITIES, YES ON PROP 36', '2024-01-01', 1),
  ('1474415', 'RECIPIENT COMMITTEE', 'ACTIVE', 'FIXTURE PROP 36 COMMITTEE B', 'FIXTURE PROP 36 COMMITTEE B', '2024-01-01', 1),
  ('811267', 'RECIPIENT COMMITTEE', 'ACTIVE', 'FIXTURE PROP 36 NO ELECTION DATE', 'FIXTURE PROP 36 NO ELECTION DATE', '2024-01-01', 1),
  ('1430371', 'RECIPIENT COMMITTEE', 'ACTIVE', 'FIXTURE MEASURE YM COMMITTEE', 'FIXTURE MEASURE YM COMMITTEE', '2024-01-01', 1);
INSERT INTO ballot_measure_links (filer_id, bal_num, bal_name, bal_juris, sup_opp, elect_date, latest_rpt, filings_n, source, number, place_key, group_key, hard_to_decide) VALUES
  ('1473129', '36', 'DRUG AND THEFT CRIME PENALTIES AND TREATMENT-MANDATED FELONIES INITIATIVE', 'Statewide', 'S', '2024-11-05', '2024-10-24', 2, 'cover', '36', 'STATEWIDE', 'P|36', NULL),
  ('1474415', '36', 'Allows Felony Charges and Increases Sentences for Certain Drug and Theft Crimes', 'State of California', 'O', '2024-11-05', '2024-10-24', 1, 'cover', '36', 'STATEWIDE', 'P|36', NULL),
  ('811267', '36', 'Drug and Theft Crime Penalties and Treatment-Mandated Felonies Initiative', 'STATE', 'S', NULL, '2024-07-31', 1, 'cover', '36', 'STATEWIDE', 'P|36', NULL),
  ('1457476', NULL, 'CASTILLO FOR ASSEMBLY 2024; LETICIA - Yes on Prop 36', 'Statewide', 'S', NULL, NULL, 0, 'committee name', '36', 'STATEWIDE', 'P|36', 'named in the committee name only; no cover-page link'),
  ('1430371', 'YM', 'Measure YM', 'City of Berkeley', 'S', NULL, '2024-07-31', 1, 'cover', 'YM', 'CITY OF BERKELEY', NULL, 'local measure, election blank');
INSERT INTO measures (group_key, kind, number, place, election, official_title, guide_url, support_n, oppose_n, unstated_n, largest_committee_cents) VALUES
  ('P|36', 'prop', '36', 'Statewide', '2024-11-05', 'Allows Felony Charges and Increases Sentences for Certain Drug and Theft Crimes. Initiative Statute.', 'https://vigarchive.sos.ca.gov/2024/general/propositions/36/', 3, 1, 0, 1070067);
