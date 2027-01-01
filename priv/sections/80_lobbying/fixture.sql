-- Fixture for tests: two firms, two employers, one matched pair, one one-sided.
INSERT INTO lobby_filers (filer_id, kind, name, name_key, total_cents, other_side_cents, counterparties, filings_n, latest_rpt) VALUES
  ('F90001', 'firm', 'Acme Advocacy LLC', 'ACME ADVOCACY LLC', 250000, 250000, 2, 1, '2024-10-31'),
  ('F90002', 'firm', 'Solo Lobbyist Inc', 'SOLO LOBBYIST INC', 100000, NULL, 1, 1, '2024-10-31'),
  ('E90001', 'employer', 'Widget Makers of California', 'WIDGET MAKERS OF CALIFORNIA', 150000, 150000, 1, 1, '2024-10-31'),
  ('E90002', 'employer', 'Riverside Hospital Group', 'RIVERSIDE HOSPITAL GROUP', 100000, 100000, 1, 1, '2024-10-31');
INSERT INTO lobby_payments (filing_id, amend_id, line_item, side, filer_id, other_name, other_key, other_filer_id, from_date, thru_date, rpt_date, amount_cents, memo_y) VALUES
  ('9000001', 0, '1', 'firm', 'F90001', 'Widget Makers of California', 'WIDGET MAKERS OF CALIFORNIA', 'E90001', '2024-07-01', '2024-09-30', '2024-10-31', 150000, 0),
  ('9000001', 0, '2', 'firm', 'F90001', 'Riverside Hospital Group', 'RIVERSIDE HOSPITAL GROUP', 'E90002', '2024-07-01', '2024-09-30', '2024-10-31', 100000, 1),
  ('9000002', 1, '1', 'firm', 'F90002', 'Unknown Payer Co', 'UNKNOWN PAYER CO', NULL, '2024-07-01', '2024-09-30', '2024-10-31', 100000, 0),
  ('9000003', 0, '1', 'employer', 'E90001', 'ACME ADVOCACY, LLC', 'ACME ADVOCACY, LLC', NULL, '2024-07-01', '2024-09-30', '2024-10-31', 150000, 0),
  ('9000004', 0, '1', 'employer', 'E90002', 'Acme Advocacy LLC', 'ACME ADVOCACY LLC', 'F90001', '2024-07-01', '2024-09-30', '2024-10-31', 100000, 0);
INSERT INTO lobby_pairs (firm_filer_id, firm_name, firm_key, employer_filer_id, employer_name, employer_key, firm_side_cents, employer_side_cents, periods_n, agree_n) VALUES
  ('F90001', 'Acme Advocacy LLC', 'ACME ADVOCACY LLC', 'E90002', 'Riverside Hospital Group', 'RIVERSIDE HOSPITAL GROUP', 100000, 100000, 1, 1),
  ('F90001', 'Acme Advocacy LLC', 'ACME ADVOCACY LLC', 'E90001', 'Widget Makers of California', 'WIDGET MAKERS OF CALIFORNIA', 150000, NULL, 1, 0),
  (NULL, 'ACME ADVOCACY, LLC', 'ACME ADVOCACY, LLC', 'E90001', 'Widget Makers of California', 'WIDGET MAKERS OF CALIFORNIA', NULL, 150000, 1, 0),
  ('F90002', 'Solo Lobbyist Inc', 'SOLO LOBBYIST INC', NULL, 'Unknown Payer Co', 'UNKNOWN PAYER CO', 100000, NULL, 1, 0);
INSERT INTO lobby_filings (filing_id, amend_id, form_type, filer_id, from_date, thru_date, rpt_date, rows_n, total_cents, summary_cents) VALUES
  ('9000001', 0, 'F625', 'F90001', '2024-07-01', '2024-09-30', '2024-10-31', 2, 250000, 250000),
  ('9000002', 1, 'F625', 'F90002', '2024-07-01', '2024-09-30', '2024-10-31', 1, 100000, 100000),
  ('9000003', 0, 'F635', 'E90001', '2024-07-01', '2024-09-30', '2024-10-31', 1, 150000, 150000),
  ('9000004', 0, 'F635', 'E90002', '2024-07-01', '2024-09-30', '2024-10-31', 1, 100000, NULL);
INSERT INTO lobby_excluded (reason, filings_n, rows_n, cents) VALUES ('period crosses a cycle edge', 1, 2, 12345);
