-- Money out: spending (Sch E/G), contributions made (Sch D), cash on hand
-- (Summary Page lines 5/11/12/15/16), Form 460/450/461/465, 2023-2024.
-- NO address, phone or email columns. filer_id is the PAYER committee's
-- filer_id, resolved from the cover page (filer_xrefs applied, see
-- docs/rules.md "Money out").

DROP TABLE IF EXISTS expenditures;
CREATE TABLE expenditures (
  id              INTEGER PRIMARY KEY,
  filing_id       TEXT NOT NULL,
  amend_id        INTEGER NOT NULL,
  filer_id        TEXT NOT NULL,
  schedule        TEXT NOT NULL,   -- 'E' (payments made) or 'G' (payments by agent)
  payee_naml      TEXT,
  payee_namf      TEXT,
  payee_city      TEXT,
  payee_st        TEXT,
  expn_code       TEXT,            -- raw EXPN_CODE as filed
  expn_code_label TEXT,            -- decoded against the Form 460 Schedule E code list
                                    -- (docs/decisions.md -- LOOKUP_CODES_CD has no such codes)
  description     TEXT,
  expn_date       TEXT,
  amount_cents    INTEGER NOT NULL
);

-- Schedule D: contributions and independent expenditures made this period
-- of $100+ (payments also itemized on Schedule E/F/H get summarized here).
DROP TABLE IF EXISTS contributions_made;
CREATE TABLE contributions_made (
  id               INTEGER PRIMARY KEY,
  filing_id        TEXT NOT NULL,
  amend_id         INTEGER NOT NULL,
  filer_id         TEXT NOT NULL,
  recipient_naml   TEXT,
  recipient_namf   TEXT,
  recipient_cmte_id TEXT,          -- CMTE_ID if the recipient has one -- links to /committees/:id
  support_oppose   TEXT,           -- SUP_OPP_CD: 'S' or 'O', NULL if not a ballot-measure/candidate payment
  description      TEXT,
  expn_date        TEXT,
  amount_cents     INTEGER NOT NULL
);

-- Cash on hand: one row per filing (Form 460 Summary Page only). AMOUNT_A
-- ("this period") and AMOUNT_B ("calendar year") are NEVER added together
-- or summed across filings -- see docs/rules.md "Money out".
DROP TABLE IF EXISTS cash_on_hand;
CREATE TABLE cash_on_hand (
  filing_id                      TEXT NOT NULL,
  amend_id                       INTEGER NOT NULL,
  filer_id                       TEXT NOT NULL,
  rpt_date                       TEXT,
  from_date                      TEXT,
  thru_date                      TEXT,
  beginning_cash_cents           INTEGER,  -- Line 12 (AMOUNT_A only; there is no column B)
  cash_payments_cents            INTEGER,  -- Line 15 (AMOUNT_A)
  ending_cash_cents              INTEGER,  -- Line 16 (AMOUNT_A)
  total_contributions_period_cents   INTEGER, -- Line 5, Column A
  total_contributions_calendar_cents INTEGER, -- Line 5, Column B
  total_expenditures_period_cents    INTEGER, -- Line 11, Column A
  total_expenditures_calendar_cents  INTEGER, -- Line 11, Column B
  PRIMARY KEY (filing_id, amend_id)
);

-- Schedule D as the committee itself reported it on the same filing
-- (SMRY_CD FORM_TYPE='D': Line 1 itemized, Line 2 unitemized, Line 3
-- total), next to the sum of the Schedule D rows we loaded for that
-- filing. Shown side by side on the committee page; never added together
-- and never used in place of either (docs/rules.md "Money out").
CREATE TABLE schedule_d_totals (
  filing_id                TEXT NOT NULL,
  amend_id                 INTEGER NOT NULL,
  filer_id                 TEXT NOT NULL,
  rpt_date                 TEXT,
  from_date                TEXT,
  thru_date                TEXT,
  reported_itemized_cents  INTEGER,  -- Line 1, AMOUNT_A
  reported_unitemized_cents INTEGER, -- Line 2, AMOUNT_A
  reported_total_cents     INTEGER,  -- Line 3, AMOUNT_A
  our_itemized_cents       INTEGER NOT NULL, -- sum of contributions_made rows we loaded for this filing
  our_row_count            INTEGER NOT NULL,
  PRIMARY KEY (filing_id, amend_id)
);
