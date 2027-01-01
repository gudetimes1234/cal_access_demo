# Counting rules, one section at a time

Each parity section (see `docs/parity.md`) gets its own entry here before any
code is written against it: how amendments behave in that table, which rows
count, which don't, and why. Never assume a new table behaves like
`RCPT_CD`/`CVR_CAMPAIGN_DISCLOSURE_CD` — check it first.

The existing gift-loading rule (contributions received) lives in
`lib/cal_access/ingest/rules.ex` and `priv/duckdb_ingest/02_classify.sql`,
not duplicated here.

No sections built from this epic yet. The next entry goes here when
candidate pages (`FILER_LINKS_CD`) are ready to build.

## Filers (shared registry) — built 2026-12-31

- **Table:** `FILERNAME_CD` (1,384,351 rows, 350,753 distinct `FILER_ID`), plus
  `FILER_XREF_CD` (458,832 rows, 1:1) for legacy ids.
- **Amendments:** none; a filer's rows are a history of name changes, one per
  `EFFECT_DT`. The current name is the newest `EFFECT_DT` (ties: longest
  `NAML`). Checked on ActBlue California (`1287846`, 11 name rows, the 2009
  row is newest) and CASTILLO FOR ASSEMBLY 2024 (`1457476`, one row).
- **What's loaded:** `filer_id, filer_type, status, naml, namf, namt, nams,
  display_name, effect_dt, name_rows`. Not loaded: `ADR1/2, CITY, ST, ZIP4,
  PHON, FAX, EMAIL`, and every TREASURER/RESPONSIBLE OFFICER or PAYMENT TO
  INFLUENCE row (docs/decisions.md #1).
- **Check against our own filings:** all 2,312 distinct filer ids in
  `filings` resolve to a `filers` row, 1,821 directly and 491 through
  `filer_xrefs`. Across all 20,802 cover-page filer ids in the export: 17,873
  direct, 2,752 via xref, 176 unresolved (0.8%).
- No state total exists to compare against; this table has no amounts.

## Late filings — built 2026-12-31

- **Tables:** `S497_CD` (late contributions received/made, 1,444,557
  rows), `S496_CD` (late independent expenditures, 80,895 rows), `S498_CD`
  (slate mailer late payments, 30,230 rows), plus
  `CVR_CAMPAIGN_DISCLOSURE_CD` (FORM_TYPE `F496`/`F497`/`F498`) for the
  cover page's `FILER_ID`, `RPT_DATE`, and (496/498 only) the
  supported/opposed candidate or measure, which `S496_CD` never carries
  itself.
- **In scope:** the cover page's own `RPT_DATE` (not the transaction
  date, unlike the gift pipeline's `RCPT_DATE` cut) falls in
  `[from_date, to_date]` (2023-01-01..2024-12-31), because this section
  is about *when the committee filed*, not when the underlying payment
  happened.
- **Amendments: a later `AMEND_ID` is a full restatement, same rule as
  `02_classify.sql`'s `rcpt_winner` (winner = `MAX(AMEND_ID)` over every
  row the S49x table has for that `FILING_ID`, computed before any other
  filter).** Checked on 3 real filings per table, comparing amend 0 (or
  the earliest) against the winning amendment's rows:
  - **S497** filing `2983929` (Buffy Wicks for Assembly 2024, filer
    `1456909`): amend 0 has 1 row (Google LLC, $3,000); amend 1 adds
    Boeing Company PAC ($5,500); amend 2 adds PayPal ($2,000); amend 3
    adds AFSCME Council 36 PAC ($2,000); amend 4 (winner) adds Grubhub
    ($1,500) for 5 rows totaling $14,000 -- every earlier amendment's row
    recurs unchanged in the next one, so the winner alone is the
    complete, non-duplicated set. Also checked filing `2224890`: its 12
    amendments (2018-2020) carry genuinely different contributors and
    contribution dates spanning years under one `FILING_ID` -- NOT a
    correction sequence, but out of our 2023-2024 scope entirely (its
    cover `RPT_DATE`s are all 2018-2020), so the full-restatement rule
    never has to adjudicate it for this cycle.
  - **S496** filing `2894081` (Families United for Joey Acuna for
    Assembly 2024, filer `1466863`): amend 0 has 2 rows ($22,300 "LIT &
    POS", $1,080 "WEB"); amend 1 drops to 1 row ($1,080 WEB, a higher
    cumulative-to-date figure in `EXPN_DSCR`); amend 2 and 3 (winner) both
    hold 1 row ($22,300 LIT & POS only). The winner is the final,
    corrected state.
  - **S498** filing `2950335` (Senior Advocate - a Project of the
    Coalition for California, filer `1439476`): amend 0's payment row is
    $2,611; amend 1 (winner) corrects it to $3,361, same payor, same
    date, same linked allocation row (Chris Parlier, supported).
- **`MEMO_CODE`:** the codebook (`CalAccessTablesWeb.txt`) defines
  `MEMO_CODE` identically on every CAL-ACCESS schedule table as "Memo
  amount flag" -- a system-wide convention, not the gift pipeline's
  invention, so it is reused here on its own merits. `'X'` rows are
  dropped (a sub-itemization already counted under a different
  `LINE_ITEM` on the same filing); blank/NULL rows count normally. 15
  `S496_CD` rows in-cycle hold a `MEMO_CODE` of free text (e.g.
  `"(Cumulative: $38,875.00)"`) -- a data-quality artifact, not a flag
  value -- and are kept since they are not `'X'`.
- **Rows read / loaded / left out**, at scope (winning amendment, in-cycle
  cover, `MEMO_CODE <> 'X'`):
  | Table | rows read | at winning amend | with a CVR cover row | in-cycle | final loaded |
  |---|---|---|---|---|---|
  | S497 | 1,444,557 | 1,322,638 | 1,322,637 | 86,434 | 86,156 (278 memo='X') |
  | S496 | 80,895 | 66,560 | 66,435 (125 winning rows have no cover row at all) | 6,076 | 6,031 (45 memo='X') |
  | S498 | 30,230 | 29,613 | 29,613 | 2,447 | 2,447 (0 memo='X') |

  The 125 S496 rows whose winning amendment has no matching CVR cover row
  at all (not just out of cycle -- no cover page row exists for that
  `(FILING_ID, AMEND_ID)` in the export) are left out entirely; there is
  no cover page to confirm the filer or the date against.
- **Check against the state's own totals:** these three forms have no
  summary-totals page, so the check is structural:
  - **CVR coverage:** 1,322,637 of 1,322,638 S497 rows at the winning
    amendment join a CVR cover row (99.9999%); S498 is 29,613/29,613
    (100%); S496 is 66,435/66,560 (99.8%, the 125 rows noted above).
  - **460 match:** of the 50,047 in-scope Form 497 "received" rows
    (`F497P1`), 47,232 (94.4%) find a matching gift in our `contributions`
    table for the same (resolved) filer, the contributor's name as a
    prefix match, the identical amount, and a later Form 460 whose
    reporting period covers the 497's contribution date. This is
    expected to be well under 100% and is fine as-is: the unmatched 5.6%
    are contributions a committee's Form 460 either hasn't been filed yet
    for (still within this cycle, or filed and not yet in this export),
    or where `ENTY_NAML` (a full organization name on the 497) doesn't
    match `CTRIB_NAML` (split naml/namf on the 460) as a simple prefix.
    Nothing is dropped or flagged based on this number; it is reported
    only. See docs/sections/late-filings-checks.md for the 3 PDF checks.
- **What's loaded:** see `priv/sections/40_late_filings/schema.sql`. No
  address, phone or email columns.
- **Never:** 497 amounts are never added to a committee's gift subtotal
  (`CalAccess.Filers`) -- every page labels the overlap explicitly.
