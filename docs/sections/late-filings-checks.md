# Late filings — checker packet

Raw tables: `S497_CD` (late contributions received/made), `S496_CD` (late
independent expenditures), `S498_CD` (slate mailer late payments), all
joined to `CVR_CAMPAIGN_DISCLOSURE_CD` (FORM_TYPE `F496`/`F497`/`F498`)
for the cover page's `FILER_ID`/`RPT_DATE` and, for 496/498, the
supported/opposed candidate or measure.

## The rule, in words

1. Keep a row only if the cover page's own `RPT_DATE` falls in
   2023-01-01..2024-12-31 (the cycle).
2. Within a `FILING_ID`, keep only the rows at `MAX(AMEND_ID)` -- a later
   amendment fully restates the filing; it is never a delta on top of the
   earlier one.
3. Drop a row if `MEMO_CODE = 'X'` (a sub-itemization already counted
   elsewhere on the same filing). Everything else (blank, NULL, or the
   handful of free-text `MEMO_CODE` values unique to `S496_CD`) counts.
4. Store amounts in cents, dates as ISO text. Never add a late-filing
   amount into a committee's gift total -- the same contribution is
   typically disclosed again, later, on the regular Form 460.

## Our numbers

| Table | rows read | at winning amend | with CVR cover | in-cycle | final loaded |
|---|---|---|---|---|---|
| S497 (late contributions) | 1,444,557 | 1,322,638 | 1,322,637 | 86,434 | 86,156 |
| S496 (late independent expenditures) | 80,895 | 66,560 | 66,435 | 6,076 | 6,031 |
| S498 (slate mailer late payments) | 30,230 | 29,613 | 29,613 | 2,447 | 2,447 |

Structural checks (no summary-totals page exists for any of these forms):

- CVR cover coverage at the winning amendment: S497 1,322,637/1,322,638
  (99.9999%), S496 66,435/66,560 (99.8%), S498 29,613/29,613 (100%).
- Of 50,047 in-scope Form 497 "received" rows, 47,232 (94.4%) find a
  matching gift in our `contributions` table: same resolved filer, the
  contributor's name matching as a prefix, the identical amount, and a
  later Form 460 whose reporting period covers the 497's contribution
  date. Reported only, never used to drop or flag a row.

## 3 numbers for a human to check

1. **Filing 2983929, amend 4** (Buffy Wicks for Assembly 2024).
   PDF: https://cal-access.sos.ca.gov/PDFGen/pdfgen.prg?filingid=2983929&amendid=4
   Page 1, first contribution line: **AFSCME, AFL-CIO, Council 36 PAC,
   $2,000.00, received 11/5/2024.** Ours: filer `1456909`, line item 1,
   "American Federation of State, County and Municipal Employees,
   AFL-CIO, Council 36 PAC", $2,000.00, `ctrib_date` 2024-11-05.
2. **Filing 2894081, amend 1** (Families United for Joey Acuna for
   Assembly 2024). PDF:
   https://cal-access.sos.ca.gov/PDFGen/pdfgen.prg?filingid=2894081&amendid=1
   Page 1, the one expenditure line: **$1,080.00, 2/20/2024, "WEB
   $56,880.00"**, supporting Acuna. Ours: filer `1466863`, $1,080.00,
   `exp_date` 2024-02-20, `expn_dscr` "WEB $56,880.00", `cand_naml`
   "Acuna", `sup_opp_cd` "S".
3. **Filing 2950335, amend 1** (Senior Advocate - a Project of the
   Coalition for California). PDF:
   https://cal-access.sos.ca.gov/PDFGen/pdfgen.prg?filingid=2950335&amendid=1
   Page 1: **payment received from Common Sense Consulting, Inc.,
   $3,361.00, 9/6/2024**; allocated to Chris Parlier, supported. Ours:
   filer `1439476`, payment row $3,361.00 from "Common Sense Consulting,
   Inc.", `pmt_date` 2024-09-06; allocation row $3,361.00 to "Chris
   Parlier", `sup_opp_cd` "S".
