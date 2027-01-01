# Money out -- checker packet

## The rule, in words

Three tables, all from `EXPN_CD` and `SMRY_CD`, never from `filings`
(see docs/rules.md "Money out" for why -- 31.8% of in-cycle spending
filings have no gift and would be silently missing):

- **`expenditures`**: Schedule E ("payments made") and Schedule G
  ("payments by agent") itemized rows, for Form 460/450/461/465 filings
  whose cover-page reporting period overlaps 2023-2024. Winner amendment =
  `MAX(amend_id)` over ALL of a filing's own `EXPN_CD` rows (its own amend
  sequence), `MEMO_CODE` blank/`'0'` only. Schedule G is shown but never
  summed with E (see docs/rules.md for why).
- **`contributions_made`**: Schedule D rows, same filing set and
  amendment/memo rule as above.
- **`cash_on_hand`**: one row per Form 460 filing, Summary Page lines
  5/11/12/15/16, AMOUNT_A ("this period") and AMOUNT_B ("calendar year")
  kept in separate columns, never added or summed across filings.

Filer id: resolved through `filer_xrefs` the same way every other section
does.

## Raw tables

`EXPN_CD` (FORM_TYPE IN ('D','E','G')), `SMRY_CD` (FORM_TYPE IN ('D','E',
'F460'), LINE_ITEM as named above), `CVR_CAMPAIGN_DISCLOSURE_CD`
(FORM_TYPE IN ('F460','F450','F461','F465')), `FILER_XREF_CD`.

## Our numbers

- `expenditures`: 513,749 rows (schedule='E' or 'G'); schedule='E' rows
  span 12,541 distinct filings.
- `contributions_made`: 312,300 rows, 7,658 distinct filings.
- `cash_on_hand`: 14,494 rows (one per Form 460 filing in cycle).
- Match rate vs `SMRY_CD` FORM_TYPE='E' LINE_ITEM='1': **12,534 / 12,535
  compared exactly (99.99%)**, 6 filings have no SMRY Schedule E row to
  compare against, 1 unexplained mismatch (filing 2998162, $1,140.56).
- Match rate vs `SMRY_CD` FORM_TYPE='D' LINE_ITEM='1': **7,605 / 7,644
  compared exactly (99.49%)**, 14 filings have no SMRY Schedule D row to
  compare against. The misses are filer inconsistency in how `MEMO_CODE`
  is applied on Schedule D -- see docs/rules.md for the two contradictory
  real examples (filing 2883627 vs filing 2969193).

## 3 human checks

1. **Filing 2827541, amendment 1** (the gifts section's own hand-verified
   filing). PDF:
   `https://cal-access.sos.ca.gov/PDFGen/pdfgen.prg?filingid=2827541&amendid=1`
   - Page 3 (Summary Page), Line 16 "ENDING CASH BALANCE": **$3,766.65**
     (ours: `cash_on_hand.ending_cash_cents` = 376665 for this filing).
   - Page 3, Line 6 "Payments Made" (Column A): **$1,829.26** -- not a
     number we store directly (it is Schedule E's itemized + unitemized +
     interest, lines 1+2+3); shown for cross-reference.
   - Schedule E itemized pages, "Schedule E Summary" Line 1: **$1,762.95**
     (ours: sum of 8 `expenditures` rows for this filing, schedule='E' =
     $1,762.95, exact).

2. **Filing 2883627, amendment 0** (the biggest Schedule D mismatch --
   included to show the filer-inconsistency pattern, not a clean match).
   PDF:
   `https://cal-access.sos.ca.gov/PDFGen/pdfgen.prg?filingid=2883627&amendid=0`
   - Schedule D Summary, Line 1: **$4,126,430.08** (the filing's own
     reported total, including rows it marked `MEMO_CODE='X'`).
   - Ours (`contributions_made` sum for this filing): **$250,000.00** (we
     exclude the `'X'`-marked rows, consistent with Schedule E's
     convention -- see docs/rules.md for why this one doesn't match and
     isn't expected to).

3. **Filing 2996253, amendment 0** (ActBlue California, the largest
   committee in this cycle). PDF:
   `https://cal-access.sos.ca.gov/PDFGen/pdfgen.prg?filingid=2996253&amendid=0`
   - Page 3 (Summary Page), Line 16 "ENDING CASH BALANCE": **$2,279,217.42**
     (ours: `cash_on_hand.ending_cash_cents` = 227921742 for this filing).
   - Page 3, Line 11 "TOTAL EXPENDITURES MADE" Column A: **$3,695,942.11**,
     Column B (calendar year to date): **$26,292,720.13** (ours: kept as
     two separate columns, never added).
