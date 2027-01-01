-- Late / 24-hour filings: Form 497 (late contributions received/made),
-- Form 496 (late independent expenditures), Form 498 (slate mailer late
-- payments). See docs/rules.md ("Late filings") for the counting rule.
-- NO address, phone or email columns. Ever.

DROP TABLE IF EXISTS late_contributions;
DROP TABLE IF EXISTS late_independent_expenditures;
DROP TABLE IF EXISTS late_slate_mailer_payments;

-- Form 497, S497_CD. One row per contributor/recipient line on the
-- winning amendment of an in-cycle F497 cover page. FORM_TYPE
-- distinguishes received ('F497P1') from made ('F497P2'). These amounts
-- overlap by design with a later Form 460 Schedule A gift (the same
-- contribution is disclosed twice: once fast on the 497, once later on
-- the 460) -- never added to a committee's gift total.
CREATE TABLE late_contributions (
  id             INTEGER PRIMARY KEY,
  filing_id      TEXT NOT NULL,
  amend_id       INTEGER NOT NULL,
  line_item      TEXT,
  form_type      TEXT NOT NULL,   -- 'F497P1' received, 'F497P2' made
  filer_id       TEXT,            -- CVR cover FILER_ID (the committee filing the 497)
  filer_naml     TEXT,
  other_naml     TEXT,            -- ENTY_NAML: contributor (received) or recipient (made)
  other_city     TEXT,
  other_st       TEXT,
  ctrib_emp      TEXT,
  ctrib_occ      TEXT,
  amount_cents   INTEGER NOT NULL,
  ctrib_date     TEXT,            -- ISO date the contribution was made/received
  date_thru      TEXT,
  cmte_id        TEXT,            -- CMTE_ID on the row, when the other party is a committee
  cand_naml      TEXT,
  office_cd      TEXT,
  bal_name       TEXT,
  sup_opp_cd     TEXT,
  rpt_date       TEXT NOT NULL    -- the F497 cover page's own RPT_DATE (ISO), for paging newest-first
);

-- Form 496, S496_CD. The independent expenditure itself (amount, date,
-- description). S496_CD carries no candidate/measure column -- the
-- supported/opposed candidate or ballot measure comes from the F496
-- cover page (CVR_CAMPAIGN_DISCLOSURE_CD) for the same filing, joined in
-- at load time.
CREATE TABLE late_independent_expenditures (
  id             INTEGER PRIMARY KEY,
  filing_id      TEXT NOT NULL,
  amend_id       INTEGER NOT NULL,
  line_item      TEXT,
  filer_id       TEXT,
  filer_naml     TEXT,
  amount_cents   INTEGER NOT NULL,
  exp_date       TEXT,
  expn_dscr      TEXT,
  cand_naml      TEXT,            -- from the F496 cover page
  bal_name       TEXT,
  sup_opp_cd     TEXT,
  rpt_date       TEXT NOT NULL
);

-- Form 498, S498_CD. Two kinds of row, both kept (never summed against
-- each other): 'payment' (FORM_TYPE 'F498-R', a payment the slate mailer
-- organization received) and 'allocation' (FORM_TYPE 'F498-A', the
-- portion of an earlier payment attributed to one candidate/measure).
CREATE TABLE late_slate_mailer_payments (
  id             INTEGER PRIMARY KEY,
  filing_id      TEXT NOT NULL,
  amend_id       INTEGER NOT NULL,
  line_item      TEXT,
  tran_id        TEXT,
  filer_id       TEXT,            -- the slate mailer organization (CVR cover FILER_ID)
  filer_naml     TEXT,
  kind           TEXT NOT NULL,   -- 'payment' or 'allocation'
  payor_naml     TEXT,
  amount_cents   INTEGER NOT NULL,
  pmt_date       TEXT,            -- DATE_RCVD for a payment row; NULL for an allocation row
  cand_naml      TEXT,
  bal_name       TEXT,
  sup_opp_cd     TEXT,
  rpt_date       TEXT NOT NULL
);
