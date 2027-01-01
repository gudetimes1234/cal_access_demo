-- Real rows, post-load shape (only the winning amendment, memo_code = 'X'
-- rows already dropped -- see docs/rules.md "Money out").

-- Filing 2827541 amend 1 (CASTILLO FOR ASSEMBLY 2024, filer 1457476) --
-- hand-verified against the PDF: Schedule E Summary Line 1 = $1,762.95,
-- matches the sum of these 8 rows exactly.
INSERT INTO expenditures (filing_id, amend_id, filer_id, schedule, payee_naml, payee_namf, payee_city, payee_st, expn_code, expn_code_label, description, expn_date, amount_cents) VALUES
  ('2827541', 1, '1457476', 'E', 'Checks for Less', NULL, 'Portland', 'ME', 'OFC', 'office expenses', NULL, NULL, 10576),
  ('2827541', 1, '1457476', 'E', 'Uribe Printing', NULL, 'Riverside', 'CA', 'CMP', 'campaign paraphernalia/misc.', 'Checks', NULL, 40445),
  ('2827541', 1, '1457476', 'E', 'Ackman Consulting Group', NULL, 'Corona', 'CA', 'CNS', 'campaign consultants', NULL, NULL, 50000),
  ('2827541', 1, '1457476', 'E', 'Event Helper', NULL, 'Grass Valley', 'CA', 'FND', 'fundraising events', NULL, NULL, 11300),
  ('2827541', 1, '1457476', 'E', 'Anedot', NULL, 'Dallas', 'TX', 'OFC', 'office expenses', NULL, NULL, 13424),
  ('2827541', 1, '1457476', 'E', 'Parkview Business Services', NULL, 'Grand Terrace', 'CA', 'PRO', 'professional services (legal, accounting)', NULL, NULL, 15000),
  ('2827541', 1, '1457476', 'E', 'Daley Professional Web Solutions', NULL, 'Montgomery', 'NY', 'WEB', 'information technology costs (internet, e-mail)', NULL, NULL, 24000),
  ('2827541', 1, '1457476', 'E', 'Constant Contact', NULL, 'Walthan', 'MA', 'WEB', 'information technology costs (internet, e-mail)', NULL, NULL, 11550);

INSERT INTO cash_on_hand (filing_id, amend_id, filer_id, rpt_date, from_date, thru_date,
                          beginning_cash_cents, cash_payments_cents, ending_cash_cents,
                          total_contributions_period_cents, total_contributions_calendar_cents,
                          total_expenditures_period_cents, total_expenditures_calendar_cents) VALUES
  ('2827541', 1, '1457476', '2023-08-29', '2023-01-01', '2023-06-30', 0, 182926, 376665, 1049291, 1049291, 672626, 672626);

-- Filing 2847258 amend 0 (filer 1357479) -- Schedule D, a real
-- $100+ contribution made to another committee, with its recipient's
-- committee id so the page can link to /committees/1456604.
INSERT INTO contributions_made (filing_id, amend_id, filer_id, recipient_naml, recipient_namf, recipient_cmte_id, support_oppose, description, expn_date, amount_cents) VALUES
  ('2847258', 0, '1357479', 'Blanca Rubio for Assembly 2024', NULL, '1456604', 'S', NULL, '2023-08-16', 250000);

-- Filing 2854992 amend 2 (filer 1457952) -- Schedule G, a real
-- payment made by an agent on the committee's behalf.
INSERT INTO expenditures (filing_id, amend_id, filer_id, schedule, payee_naml, payee_namf, payee_city, payee_st, expn_code, expn_code_label, description, expn_date, amount_cents) VALUES
  ('2854992', 2, '1457952', 'G', 'Aeromexico', NULL, NULL, NULL, 'TRC', 'candidate travel, lodging, and meals', NULL, '2023-09-20', 75019);

-- Amendment behavior (docs/rules.md): filing 1002967 (filer 782200) --
-- amend 0 had 3 Schedule E rows totaling $192,627.00; amend 1 resubmitted
-- those same 3 AND added a 4th, totaling $3,192,627.00. Only amend 1 (the
-- winner) is loaded -- amend 0's rows are never in the built file. These
-- real rows have no EXPN_DATE (blank in the source, same as the file), so
-- this demonstrates amendment resolution only; the real 2004 filing is
-- out of the 2023-2024 cycle and would not load on its own.
INSERT INTO expenditures (filing_id, amend_id, filer_id, schedule, payee_naml, payee_namf, payee_city, payee_st, expn_code, expn_code_label, description, expn_date, amount_cents) VALUES
  ('1002967', 1, '782200', 'E', 'Health Care Workers Union, SEIU Local 250 Political Issues Committee', NULL, 'Oakland', 'CA', 'CTB', 'contribution (nonmonetary)', NULL, NULL, 5762700),
  ('1002967', 1, '782200', 'E', 'Committee to Elect Mark Bautista', NULL, 'Madera', 'CA', 'CTB', 'contribution (nonmonetary)', NULL, NULL, 500000),
  ('1002967', 1, '782200', 'E', 'California State Council of Service Employees COPE PAC', NULL, 'Sacramento', 'CA', 'CTB', 'contribution (nonmonetary)', NULL, NULL, 13000000),
  ('1002967', 1, '782200', 'E', 'California State Council of Service Employees Political Action Issues, Defense & Advocacy', NULL, 'Sacramento', 'CA', 'CTB', 'contribution (nonmonetary)', NULL, NULL, 300000000);

-- Filing 2847258 amend 0's own Schedule D summary (SMRY_CD FORM_TYPE='D',
-- real values): Line 1 itemized $172,000.00, Line 2 $0, Line 3 $172,000.00.
-- The fixture only carries one of its Schedule D rows ($2,500), so the page
-- shows $172,000.00 reported next to $2,500.00 loaded -- exactly the
-- "side by side, never summed" shape the rule asks for.
INSERT INTO schedule_d_totals (filing_id, amend_id, filer_id, rpt_date, from_date, thru_date,
                               reported_itemized_cents, reported_unitemized_cents, reported_total_cents,
                               our_itemized_cents, our_row_count) VALUES
  ('2847258', 0, '1357479', '2023-10-02', '2023-07-01', '2023-09-30', 17200000, 0, 17200000, 250000, 1);
