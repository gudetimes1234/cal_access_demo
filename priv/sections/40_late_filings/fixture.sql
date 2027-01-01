-- Real rows, already resolved to the winning amendment (the same state
-- load.sql would produce), from priv/data/calaccess.sqlite3.
--
-- late_contributions:
--   * filing_id 2983929 (Buffy Wicks for Assembly 2024, filer 1456909),
--     amend_id 4 -- the filing that had amend_id 0..4 checked in
--     docs/rules.md for the amendment rule. 5 rows, all received
--     (F497P1), reported 2024-11-06.
--   * filing_id 2876772 (CASTILLO FOR ASSEMBLY 2024, filer 1457476, the
--     filer this section is asked to cover), amend_id 0, no amendment --
--     one row received from Essayli For Assembly 2024's committee.
INSERT INTO late_contributions (filing_id, amend_id, line_item, form_type, filer_id, filer_naml,
                                other_naml, ctrib_emp, ctrib_occ, amount_cents, ctrib_date, cmte_id,
                                rpt_date) VALUES
  ('2983929', 4, '1', 'F497P1', '1456909', 'Buffy Wicks for Assembly 2024',
   'American Federation of State, County and Municipal Employees, AFL-CIO, Council 36 PAC',
   NULL, NULL, 200000, '2024-11-05', '747152', '2024-11-06'),
  ('2983929', 4, '2', 'F497P1', '1456909', 'Buffy Wicks for Assembly 2024',
   'Google LLC and Affiliated Entities (Responsible Officer - Mark Isakowitz)',
   NULL, NULL, 300000, '2024-11-05', NULL, '2024-11-06'),
  ('2983929', 4, '3', 'F497P1', '1456909', 'Buffy Wicks for Assembly 2024',
   'Grubhub', NULL, NULL, 150000, '2024-11-05', NULL, '2024-11-06'),
  ('2983929', 4, '4', 'F497P1', '1456909', 'Buffy Wicks for Assembly 2024',
   'PayPal', NULL, NULL, 200000, '2024-11-05', NULL, '2024-11-06'),
  ('2983929', 4, '5', 'F497P1', '1456909', 'Buffy Wicks for Assembly 2024',
   'The Boeing Company PAC', NULL, NULL, 550000, '2024-11-05', '1329180', '2024-11-06'),
  ('2876772', 0, '1', 'F497P1', '1457476', 'CASTILLO FOR ASSEMBLY 2024; LETICIA',
   'Essayli For Assembly 2024', NULL, NULL, 550000, '2024-01-29', '1457485', '2024-01-30');

-- late_independent_expenditures: filing_id 2894081 (Families United for
-- Joey Acuna for Assembly 2024, filer 1466863), amend_id 1 of 0..1 (the
-- amend pair checked in docs/rules.md). The F496 cover page (CAND_NAML
-- 'Acuna', SUP_OPP_CD 'S') is joined in at load time since S496_CD never
-- carries it.
INSERT INTO late_independent_expenditures (filing_id, amend_id, line_item, filer_id, filer_naml,
                                           amount_cents, exp_date, expn_dscr, cand_naml, sup_opp_cd,
                                           rpt_date) VALUES
  ('2894081', 1, '1', '1466863', 'Families United for Joey Acuna for Assembly 2024',
   108000, '2024-02-20', 'WEB $56,880.00', 'Acuna', 'S', '2024-02-21');

-- late_slate_mailer_payments: filing_id 2950335 (Senior Advocate - a
-- Project of the Coalition for California, filer 1439476), amend_id 1 of
-- 0..1. One 'payment' row (F498-R) and its linked 'allocation' row
-- (F498-A, same TRAN_ID prefix on the real filing; kept separate here,
-- never summed together).
INSERT INTO late_slate_mailer_payments (filing_id, amend_id, line_item, tran_id, filer_id, filer_naml,
                                        kind, payor_naml, amount_cents, pmt_date, cand_naml,
                                        sup_opp_cd, rpt_date) VALUES
  ('2950335', 1, '1', 'INC206', '1439476', 'Senior Advocate - a Project of the Coalition for California',
   'payment', 'Common Sense Consulting, Inc.', 336100, '2024-09-06', NULL, NULL, '2024-09-09'),
  ('2950335', 1, '2', 'IDT4', '1439476', 'Senior Advocate - a Project of the Coalition for California',
   'allocation', 'Parlier', 336100, NULL, 'Chris Parlier', 'S', '2024-09-09');
