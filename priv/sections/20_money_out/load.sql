-- Money out (docs/rules.md "Money out" has the full rule). Reads EXPN_CD
-- (Schedules D/E/G) and SMRY_CD directly; never reuses `filings` because
-- 3,723 of 11,719 in-cycle spending filings (31.8%) have no gift and so
-- never made it into that table (checked 2026-12-31, see docs/rules.md).
-- The filing set here is derived straight from CVR_CAMPAIGN_DISCLOSURE_CD,
-- the SAME winner-amendment rule 02_classify.sql uses (MAX(amend_id) over
-- ALL of a filing's rows, computed before any other filter), just applied
-- to the cover page's own amend_id sequence instead of RCPT_CD's (EXPN_CD
-- has no FILER_ID column -- only the cover page does).

SET memory_limit = '2GB';
SET threads = 2;

-- ===================== Cover pages (Form 460/450/461/465) =====================

CREATE OR REPLACE TEMP TABLE cvr_raw AS
  SELECT FILING_ID AS filing_id, try_cast(AMEND_ID AS INTEGER) AS amend_id, FORM_TYPE AS form_type,
         trim(FILER_ID) AS filer_id, calaccess_parse_date(RPT_DATE) AS rpt_date,
         calaccess_parse_date(FROM_DATE) AS from_date, calaccess_parse_date(THRU_DATE) AS thru_date
  FROM read_parquet(getvariable('parquet_dir') || '/cvr_campaign_disclosure_cd.parquet');

-- Winner = MAX(amend_id) over ALL of a filing's cover rows, before any
-- other filter -- mirrors 02_classify.sql's rcpt_winner exactly, just on
-- CVR instead of RCPT (CVR is this section's only source of amend_id per
-- filing_id that also carries FILER_ID).
CREATE OR REPLACE TEMP TABLE cvr_winner AS
  SELECT filing_id, max(amend_id) AS winning_amend_id FROM cvr_raw GROUP BY 1;

CREATE OR REPLACE TEMP TABLE covers AS
  SELECT c.filing_id, c.amend_id, c.form_type,
         coalesce((SELECT x.filer_id FROM sq.filer_xrefs x WHERE x.xref_id = c.filer_id), c.filer_id) AS filer_id,
         c.rpt_date, c.from_date, c.thru_date
  FROM cvr_raw c JOIN cvr_winner w ON w.filing_id = c.filing_id AND w.winning_amend_id = c.amend_id
  WHERE c.form_type IN ('F460', 'F450', 'F461', 'F465') AND c.filer_id IS NOT NULL AND c.filer_id <> '';

-- Cycle scope lives on the FILING (its reporting period must overlap
-- 2023-2024), never on the individual EXPN_CD row's own date: 59.6% of
-- Schedule E rows across all years have a blank EXPN_DATE (checked
-- 2026-12-31, e.g. filing 2827541/1's 8 rows, including the hand-verified
-- one) even though the filing's own period and amount are known. Filtering
-- by row date would silently drop those filings to zero spending, which is
-- the "show a zero when the truth is we don't have this" Never-rule.
CREATE OR REPLACE TEMP TABLE covers_in_cycle AS
  SELECT * FROM covers
  WHERE from_date <= getvariable('to_date')::DATE AND thru_date >= getvariable('from_date')::DATE;

-- ===================== EXPN_CD: Schedules D/E/G =====================
-- Amendment check (docs/rules.md): filing 3157071 amend 0 vs amend 12 --
-- each amendment resubmits ALL of a filing's E/D/G rows (superseding),
-- never a diff. Winner = MAX(amend_id) over ALL of a filing's EXPN_CD
-- rows, before any other filter -- EXPN_CD is this section's own
-- "transaction table", so it gets its own winner exactly like RCPT_CD
-- does, rather than borrowing the cover page's.

CREATE OR REPLACE TEMP TABLE expn_raw AS
  SELECT row_number() OVER () AS stg_id, FILING_ID AS filing_id, try_cast(AMEND_ID AS INTEGER) AS amend_id,
         FORM_TYPE AS schedule, PAYEE_NAML AS payee_naml, PAYEE_NAMF AS payee_namf,
         PAYEE_CITY AS payee_city, PAYEE_ST AS payee_st, EXPN_CODE AS expn_code, EXPN_DSCR AS description,
         calaccess_parse_date(EXPN_DATE) AS expn_date, calaccess_parse_amount(AMOUNT) AS amount,
         nullif(trim(MEMO_CODE), '') AS memo_code, CMTE_ID AS cmte_id, SUP_OPP_CD AS sup_opp_cd
  FROM read_parquet(getvariable('parquet_dir') || '/expn_cd.parquet')
  WHERE FORM_TYPE IN ('D', 'E', 'G');

CREATE OR REPLACE TEMP TABLE expn_winner AS
  SELECT filing_id, max(amend_id) AS winning_amend_id FROM expn_raw GROUP BY 1;

-- Rows that count: winning amendment, the filing belongs to a covers_in_cycle
-- filing (see above), a clean amount, and a MEMO_CODE this schedule treats
-- as real money (the meaning of MEMO_CODE is NOT the same on every
-- schedule -- checked 2026-12-31, see docs/rules.md "Money out"):
--   * Schedule E/G: MEMO_CODE = 'X' rows are confirmed sub-itemizations of
--     an already-counted parent row (BAKREF_TID points at it; checked
--     filing 591479 amend 0). Drop them, or the parent's total is
--     double-counted.
--   * Schedule D: MEMO_CODE = 'X' rows were wrongly dropped by this same
--     rule until this check. Checked every Schedule D memo-'X' row
--     against every non-memo row in the same filing by BAKREF_TID/TRAN_ID:
--     0 of 383 match a parent row. They are not sub-itemizations -- they
--     are real, separately-reported spending (transfers between
--     committees ("PET"), field program expenses, ad buys, "contribution
--     made by sponsor"). Filing 2883627 proves the cost of dropping them:
--     its Schedule D memo-'X' rows alone total $3,876,430.08 of the
--     filing's own reported $4,126,430.08 (93.9%). Schedule D keeps these.
-- The rare 'Y'/'S'/'y' codes (471 rows total across D+E) have no form-text
-- meaning on any schedule and stay excluded everywhere (docs/decisions.md).
CREATE OR REPLACE TEMP TABLE expn_final AS
  SELECT e.*
  FROM expn_raw e
  JOIN expn_winner w ON w.filing_id = e.filing_id AND w.winning_amend_id = e.amend_id
  JOIN covers_in_cycle c ON c.filing_id = e.filing_id
  WHERE e.amount IS NOT NULL
    AND (
      (e.schedule IN ('E', 'G') AND coalesce(e.memo_code, '0') = '0')
      OR (e.schedule = 'D' AND coalesce(e.memo_code, '0') IN ('0', 'X'))
    );

-- Expense code labels straight from the Form 460 instructions (the fixed
-- list printed on the Schedule E continuation sheet) -- NOT LOOKUP_CODES_CD,
-- which (checked 2026-12-31) has no rows at all for expense codes; see
-- docs/decisions.md.
CREATE OR REPLACE MACRO money_out_expn_code_label(code) AS (
  CASE upper(trim(coalesce(code, '')))
    WHEN 'CMP' THEN 'campaign paraphernalia/misc.'
    WHEN 'CNS' THEN 'campaign consultants'
    WHEN 'CTB' THEN 'contribution (nonmonetary)'
    WHEN 'CVC' THEN 'civic donations'
    WHEN 'FIL' THEN 'candidate filing/ballot fees'
    WHEN 'FND' THEN 'fundraising events'
    WHEN 'IND' THEN 'independent expenditure supporting/opposing others'
    WHEN 'LEG' THEN 'legal defense'
    WHEN 'LIT' THEN 'campaign literature and mailings'
    WHEN 'MBR' THEN 'member communications'
    WHEN 'MTG' THEN 'meetings and appearances'
    WHEN 'OFC' THEN 'office expenses'
    WHEN 'PET' THEN 'petition circulating'
    WHEN 'PHO' THEN 'phone banks'
    WHEN 'POL' THEN 'polling and survey research'
    WHEN 'POS' THEN 'postage, delivery and messenger services'
    WHEN 'PRO' THEN 'professional services (legal, accounting)'
    WHEN 'PRT' THEN 'print ads'
    WHEN 'RAD' THEN 'radio airtime and production costs'
    WHEN 'RFD' THEN 'returned contributions'
    WHEN 'SAL' THEN 'campaign workers'' salaries'
    WHEN 'TEL' THEN 't.v. or cable airtime and production costs'
    WHEN 'TRC' THEN 'candidate travel, lodging, and meals'
    WHEN 'TRS' THEN 'staff/spouse travel, lodging, and meals'
    WHEN 'TSF' THEN 'transfer between committees of the same candidate/sponsor'
    WHEN 'VOT' THEN 'voter registration'
    WHEN 'WEB' THEN 'information technology costs (internet, e-mail)'
  END
);

INSERT INTO sq.expenditures (filing_id, amend_id, filer_id, schedule, payee_naml, payee_namf,
                             payee_city, payee_st, expn_code, expn_code_label, description,
                             expn_date, amount_cents)
  SELECT e.filing_id, e.amend_id, c.filer_id, e.schedule, e.payee_naml, e.payee_namf,
         e.payee_city, e.payee_st, e.expn_code, money_out_expn_code_label(e.expn_code), e.description,
         strftime(e.expn_date, '%Y-%m-%d'), (e.amount * 100)::BIGINT
  FROM expn_final e
  JOIN covers_in_cycle c ON c.filing_id = e.filing_id
  WHERE e.schedule IN ('E', 'G')
  ORDER BY e.filing_id, e.amend_id, e.stg_id;

INSERT INTO sq.contributions_made (filing_id, amend_id, filer_id, recipient_naml, recipient_namf,
                                   recipient_cmte_id, support_oppose, description, expn_date, amount_cents)
  SELECT e.filing_id, e.amend_id, c.filer_id, e.payee_naml, e.payee_namf,
         nullif(trim(e.cmte_id), ''), nullif(trim(e.sup_opp_cd), ''), e.description,
         strftime(e.expn_date, '%Y-%m-%d'), (e.amount * 100)::BIGINT
  FROM expn_final e
  JOIN covers_in_cycle c ON c.filing_id = e.filing_id
  WHERE e.schedule = 'D'
  ORDER BY e.filing_id, e.amend_id, e.stg_id;

-- Exact-cents check, same invariant 03_load_sqlite.sql runs for gifts.
SELECT CASE WHEN (SELECT sum(amount) FROM expn_final)
         <> (SELECT sum(amount * 100)::DECIMAL(18, 2) / 100 FROM expn_final)
  THEN error('BUILD HALTED (money_out): amount -> cents conversion is not exact') END;

-- ===================== SMRY_CD: cash on hand (Form 460 only) =====================
-- Lines 12/15/16 (AMOUNT_A only -- there is no column B on those lines),
-- 5 and 11 (AMOUNT_A and AMOUNT_B kept separate, never added or summed
-- across filings -- docs/rules.md).

CREATE OR REPLACE TEMP TABLE smry_raw AS
  SELECT FILING_ID AS filing_id, try_cast(AMEND_ID AS INTEGER) AS amend_id, trim(LINE_ITEM) AS line_item,
         calaccess_parse_amount(AMOUNT_A) AS amount_a, calaccess_parse_amount(AMOUNT_B) AS amount_b
  FROM read_parquet(getvariable('parquet_dir') || '/smry_cd.parquet')
  WHERE FORM_TYPE = 'F460' AND trim(LINE_ITEM) IN ('5', '11', '12', '15', '16');

INSERT INTO sq.cash_on_hand (filing_id, amend_id, filer_id, rpt_date, from_date, thru_date,
                             beginning_cash_cents, cash_payments_cents, ending_cash_cents,
                             total_contributions_period_cents, total_contributions_calendar_cents,
                             total_expenditures_period_cents, total_expenditures_calendar_cents)
  SELECT c.filing_id, c.amend_id, c.filer_id, strftime(c.rpt_date, '%Y-%m-%d'),
         strftime(c.from_date, '%Y-%m-%d'), strftime(c.thru_date, '%Y-%m-%d'),
         (MAX(CASE WHEN s.line_item = '12' THEN s.amount_a END) * 100)::BIGINT,
         (MAX(CASE WHEN s.line_item = '15' THEN s.amount_a END) * 100)::BIGINT,
         (MAX(CASE WHEN s.line_item = '16' THEN s.amount_a END) * 100)::BIGINT,
         (MAX(CASE WHEN s.line_item = '5' THEN s.amount_a END) * 100)::BIGINT,
         (MAX(CASE WHEN s.line_item = '5' THEN s.amount_b END) * 100)::BIGINT,
         (MAX(CASE WHEN s.line_item = '11' THEN s.amount_a END) * 100)::BIGINT,
         (MAX(CASE WHEN s.line_item = '11' THEN s.amount_b END) * 100)::BIGINT
  FROM covers_in_cycle c
  JOIN smry_raw s ON s.filing_id = c.filing_id AND s.amend_id = c.amend_id
  WHERE c.form_type = 'F460'
  GROUP BY c.filing_id, c.amend_id, c.filer_id, c.rpt_date, c.from_date, c.thru_date
  ORDER BY c.filing_id;

-- ---------------------------------------------------------------------------
-- Schedule D reported totals next to ours, per filing (Form 460 only; the
-- Schedule D summary lives on the F460 Summary Page).
CREATE OR REPLACE TEMP TABLE smry_d AS
  SELECT FILING_ID AS filing_id, try_cast(AMEND_ID AS INTEGER) AS amend_id, trim(LINE_ITEM) AS line_item,
         calaccess_parse_amount(AMOUNT_A) AS amount_a
  FROM read_parquet(getvariable('parquet_dir') || '/smry_cd.parquet')
  WHERE FORM_TYPE = 'D' AND trim(LINE_ITEM) IN ('1', '2', '3');

CREATE OR REPLACE TEMP TABLE ours_d AS
  SELECT filing_id, amend_id, sum(amount_cents) AS our_cents, count(*) AS n
  FROM sq.contributions_made GROUP BY 1, 2;

INSERT INTO sq.schedule_d_totals (filing_id, amend_id, filer_id, rpt_date, from_date, thru_date,
                                  reported_itemized_cents, reported_unitemized_cents, reported_total_cents,
                                  our_itemized_cents, our_row_count)
  SELECT c.filing_id, c.amend_id, c.filer_id, strftime(c.rpt_date, '%Y-%m-%d'),
         strftime(c.from_date, '%Y-%m-%d'), strftime(c.thru_date, '%Y-%m-%d'),
         (MAX(CASE WHEN s.line_item = '1' THEN s.amount_a END) * 100)::BIGINT,
         (MAX(CASE WHEN s.line_item = '2' THEN s.amount_a END) * 100)::BIGINT,
         (MAX(CASE WHEN s.line_item = '3' THEN s.amount_a END) * 100)::BIGINT,
         coalesce(MAX(o.our_cents), 0), coalesce(MAX(o.n), 0)
  FROM covers_in_cycle c
  JOIN smry_d s ON s.filing_id = c.filing_id AND s.amend_id = c.amend_id
  LEFT JOIN ours_d o ON o.filing_id = c.filing_id AND o.amend_id = c.amend_id
  WHERE c.form_type = 'F460'
  GROUP BY c.filing_id, c.amend_id, c.filer_id, c.rpt_date, c.from_date, c.thru_date
  HAVING MAX(CASE WHEN s.line_item = '1' THEN s.amount_a END) IS NOT NULL OR MAX(o.our_cents) IS NOT NULL
  ORDER BY c.filing_id;
