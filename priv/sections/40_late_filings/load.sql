-- Rule (docs/rules.md, "Late filings"):
--   * In scope: the cover page (CVR_CAMPAIGN_DISCLOSURE_CD, FORM_TYPE
--     'F496'/'F497'/'F498') has its own RPT_DATE inside
--     [from_date, to_date] (the same BETWEEN check 02_classify.sql runs
--     on a gift's RCPT_DATE, applied here to the cover page's RPT_DATE --
--     see docs/sections.md's brief for why the cover date, not the
--     transaction date, is the right cut for this section).
--   * Amendments: winner = MAX(AMEND_ID) over ALL of a filing_id's rows in
--     the S49x table itself (same rule as 02_classify.sql's rcpt_winner,
--     computed before any other filter) -- a later amendment is a full
--     restatement, never a delta. Checked on real filing_ids, see
--     docs/rules.md for the filing ids and what was compared.
--   * MEMO_CODE: the codebook defines MEMO_CODE identically on every
--     CAL-ACCESS schedule table as "Memo amount flag" (CalAccessTablesWeb.txt) --
--     not a gift-pipeline invention. 'X' marks a sub-itemization already
--     counted under a different LINE_ITEM on the same filing; those rows
--     are dropped here, same as every other schedule. Rows in S496_CD
--     where MEMO_CODE holds free text (a handful of rows, a known data
--     quality issue in that column, not a flag value) are NOT 'X' and
--     are kept.

-- ===================== Cover pages (CVR) =====================

CREATE OR REPLACE TEMP TABLE late_cvr AS
  SELECT filing_id, try_cast(amend_id AS INTEGER) AS amend_id, trim(form_type) AS form_type,
         nullif(trim(filer_id), '') AS filer_id, nullif(trim(filer_naml), '') AS filer_naml,
         calaccess_parse_date(rpt_date) AS rpt_date,
         nullif(trim(cand_naml), '') AS cand_naml, nullif(trim(bal_name), '') AS bal_name,
         nullif(trim(sup_opp_cd), '') AS sup_opp_cd
  FROM read_parquet(getvariable('parquet_dir') || '/cvr_campaign_disclosure_cd.parquet')
  WHERE trim(form_type) IN ('F496', 'F497', 'F498');

-- ===================== Form 497: late contributions =====================

CREATE OR REPLACE TEMP TABLE s497_raw AS
  SELECT *, try_cast(amend_id AS INTEGER) AS amend_id_int
  FROM read_parquet(getvariable('parquet_dir') || '/s497_cd.parquet');

CREATE OR REPLACE TEMP TABLE s497_winner AS
  SELECT filing_id, max(amend_id_int) AS winning_amend_id FROM s497_raw GROUP BY filing_id;

INSERT INTO sq.late_contributions (filing_id, amend_id, line_item, form_type, filer_id, filer_naml,
                                   other_naml, other_city, other_st, ctrib_emp, ctrib_occ,
                                   amount_cents, ctrib_date, date_thru, cmte_id, cand_naml, office_cd,
                                   bal_name, sup_opp_cd, rpt_date)
  SELECT s.filing_id, s.amend_id_int, s.line_item, trim(s.form_type),
         c.filer_id, c.filer_naml,
         nullif(trim(s.enty_naml), ''), nullif(trim(s.enty_city), ''), nullif(trim(s.enty_st), ''),
         nullif(trim(s.ctrib_emp), ''), nullif(trim(s.ctrib_occ), ''),
         (calaccess_parse_amount(s.amount) * 100)::BIGINT,
         strftime(calaccess_parse_date(s.ctrib_date), '%Y-%m-%d'),
         strftime(calaccess_parse_date(s.date_thru), '%Y-%m-%d'),
         nullif(trim(s.cmte_id), ''), nullif(trim(s.cand_naml), ''), nullif(trim(s.office_cd), ''),
         nullif(trim(s.bal_name), ''), nullif(trim(s.sup_opp_cd), ''),
         strftime(c.rpt_date, '%Y-%m-%d')
  FROM s497_raw s
  JOIN s497_winner w ON w.filing_id = s.filing_id AND w.winning_amend_id = s.amend_id_int
  JOIN late_cvr c ON c.filing_id = s.filing_id AND c.amend_id = s.amend_id_int AND c.form_type = 'F497'
  WHERE c.rpt_date BETWEEN getvariable('from_date')::DATE AND getvariable('to_date')::DATE
    AND coalesce(trim(s.memo_code), '') <> 'X'
    AND calaccess_parse_amount(s.amount) IS NOT NULL
  ORDER BY s.filing_id, s.line_item;

-- ===================== Form 496: late independent expenditures =====================

CREATE OR REPLACE TEMP TABLE s496_raw AS
  SELECT *, try_cast(amend_id AS INTEGER) AS amend_id_int
  FROM read_parquet(getvariable('parquet_dir') || '/s496_cd.parquet');

CREATE OR REPLACE TEMP TABLE s496_winner AS
  SELECT filing_id, max(amend_id_int) AS winning_amend_id FROM s496_raw GROUP BY filing_id;

INSERT INTO sq.late_independent_expenditures (filing_id, amend_id, line_item, filer_id, filer_naml,
                                              amount_cents, exp_date, expn_dscr, cand_naml, bal_name,
                                              sup_opp_cd, rpt_date)
  SELECT s.filing_id, s.amend_id_int, s.line_item, c.filer_id, c.filer_naml,
         (calaccess_parse_amount(s.amount) * 100)::BIGINT,
         strftime(calaccess_parse_date(s.exp_date), '%Y-%m-%d'),
         nullif(trim(s.expn_dscr), ''), c.cand_naml, c.bal_name, c.sup_opp_cd,
         strftime(c.rpt_date, '%Y-%m-%d')
  FROM s496_raw s
  JOIN s496_winner w ON w.filing_id = s.filing_id AND w.winning_amend_id = s.amend_id_int
  JOIN late_cvr c ON c.filing_id = s.filing_id AND c.amend_id = s.amend_id_int AND c.form_type = 'F496'
  WHERE c.rpt_date BETWEEN getvariable('from_date')::DATE AND getvariable('to_date')::DATE
    -- MEMO_CODE on S496_CD is sometimes free text, not a flag (see rule
    -- above) -- only an exact 'X' is dropped.
    AND coalesce(trim(s.memo_code), '') <> 'X'
    AND calaccess_parse_amount(s.amount) IS NOT NULL
  ORDER BY s.filing_id, s.line_item;

-- ===================== Form 498: slate mailer late payments =====================

CREATE OR REPLACE TEMP TABLE s498_raw AS
  SELECT *, try_cast(amend_id AS INTEGER) AS amend_id_int
  FROM read_parquet(getvariable('parquet_dir') || '/s498_cd.parquet');

CREATE OR REPLACE TEMP TABLE s498_winner AS
  SELECT filing_id, max(amend_id_int) AS winning_amend_id FROM s498_raw GROUP BY filing_id;

INSERT INTO sq.late_slate_mailer_payments (filing_id, amend_id, line_item, tran_id, filer_id,
                                           filer_naml, kind, payor_naml, amount_cents, pmt_date,
                                           cand_naml, bal_name, sup_opp_cd, rpt_date)
  SELECT s.filing_id, s.amend_id_int, s.line_item, nullif(trim(s.tran_id), ''), c.filer_id, c.filer_naml,
         CASE WHEN trim(s.form_type) = 'F498-R' THEN 'payment' ELSE 'allocation' END,
         nullif(trim(s.payor_naml), ''),
         (calaccess_parse_amount(coalesce(s.amt_rcvd, s.amt_attrib)) * 100)::BIGINT,
         strftime(calaccess_parse_date(s.date_rcvd), '%Y-%m-%d'),
         nullif(trim(s.cand_naml), ''), nullif(trim(s.bal_name), ''), nullif(trim(s.sup_opp_cd), ''),
         strftime(c.rpt_date, '%Y-%m-%d')
  FROM s498_raw s
  JOIN s498_winner w ON w.filing_id = s.filing_id AND w.winning_amend_id = s.amend_id_int
  JOIN late_cvr c ON c.filing_id = s.filing_id AND c.amend_id = s.amend_id_int AND c.form_type = 'F498'
  WHERE c.rpt_date BETWEEN getvariable('from_date')::DATE AND getvariable('to_date')::DATE
    AND coalesce(trim(s.memo_code), '') <> 'X'
    AND calaccess_parse_amount(coalesce(s.amt_rcvd, s.amt_attrib)) IS NOT NULL
  ORDER BY s.filing_id, s.line_item;
