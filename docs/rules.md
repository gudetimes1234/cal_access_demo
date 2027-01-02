# Counting rules, one section at a time

Each parity section (see `docs/parity.md`) gets its own entry here before any
code is written against it: how amendments behave in that table, which rows
count, which don't, and why. Never assume a new table behaves like
`RCPT_CD`/`CVR_CAMPAIGN_DISCLOSURE_CD` — check it first.

The existing gift-loading rule (contributions received) lives in
`lib/cal_access/ingest/rules.ex` and `priv/duckdb_ingest/02_classify.sql`,
not duplicated here.


## Gift dates: filing-period rule (approved 2027-01-01, prompts/20-finish-cal-access.md)

- Cycle membership is decided filing by filing, from the winning cover
  page's period, in `priv/duckdb_ingest/02_classify.sql`
  (`calaccess_period_class`):
  - **Valid period fully inside 2023-2024:** keep every gift on the
    filing, whatever the gift's own date.
  - **Valid period fully outside:** drop every gift (bucket
    `out_of_cycle`).
  - **Blank, broken or crossing the edge:** decide gift by gift on
    `RCPT_DATE`, exactly as before.
- "Valid" = starts before it ends, lasts 366 days or less, and does not
  end after the filing's `RPT_DATE`. Census on the 2026-12-29 export, over
  the 9,360 filings we load gifts from: 9,086 valid (9,071 inside, 15
  outside), 176 Form 496 covers with blank periods, 87 ending after their
  report date (66 by 1-7 days: pre-election statements filed early), 11
  other. The 274 invalid ones fall to the per-gift rule.
- A kept gift whose own date lies outside its filing's period gets
  `date_outside_period = 1` and is shown as filed with "(may be a typo)".
  Dates are never corrected.
- Rows with an unparseable `RCPT_DATE` stay `rejected` (reported in
  `meta.rcpt_rows_rejected`) even on an inside filing: a blank date is
  not a date. (Deviation from "whatever their dates", stated here.)
- Before/after numbers: docs/progress.md, 2027-01-01 entry.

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

## Filing history — built 2026-12-31

- **Table chosen:** `FILER_FILINGS_CD` (2,966,450 rows, 2,717,944 distinct
  `FILING_ID`, 209,071 distinct `FILER_ID` (187,198 after excluding LOG rows, see below)). It lists the most filings per
  filer with the fewest gaps of the four sources evaluated: `FILINGS_CD`
  (2,721,336 rows, all unique `FILING_ID`, but no `FILER_ID` and no
  amendment number); `CVR_CAMPAIGN_DISCLOSURE_CD` (727,755 rows, 652,889
  distinct `FILING_ID` — only e-filed campaign cover pages, misses every
  F497/F601-F645/etc. filing entirely); `EFS_FILING_LOG_CD` (no `FILING_ID`
  column at all — a submission-processing log, not a filer index).
- **Amendments:** `FILING_SEQUENCE` is the amendment number (0 = original),
  checked against filing 2827541/filer 1457476: sequence 0 and 1 match the
  cover page's own `AMEND_ID` on `CVR_CAMPAIGN_DISCLOSURE_CD` 1:1. No
  duplicate `(filer_id, filing_id, amend_id)` rows in the source. 10,245
  filing_ids (0.5%) have a different `FORM_ID` or `FILER_ID` across their
  own amendments — each row is listed as its own row, never normalized to
  match a sibling. 1,564 filing_ids have a gap in the amendment sequence
  (e.g. 0, 2); `is_latest` (the row with the highest surviving `amend_id`
  for that `filing_id`) is unaffected by a gap.
- **Excluded:** `STMNT_TYPE` 10005 ("LOG") and 10006 ("LOG/AMENDMENT")
  rows — 838,583 of them. These are internal index entries, not filings a
  visitor would see: only 72 have any matching row in
  `CVR_CAMPAIGN_DISCLOSURE_CD` at all (checked against the full lake), and
  `FILINGS_CD.FILING_TYPE` for these same filing_ids is '22005' ("AMS"),
  never '22001' ("ELECTRONIC"). Nothing with real content is hidden by this
  exclusion.
- **What's loaded:** `filer_id, filing_id, amend_id, form_id, period_id,
  rpt_start, rpt_end, rpt_date, filing_date, is_latest`. Not loaded:
  `USER_ID, SPECIAL_AUDIT, FINE_AUDIT, SESSION_ID` (internal bookkeeping,
  no address/phone/email columns exist on this table).
- **Scope (docs/decisions.md #4):** all years were tried first; the table
  plus its two indexes measured 238.9 MB, over the 150 MB section budget.
  Fell back to filings whose `FILING_DATE` is 2015-01-01 or later: 871,993
  of 2,127,867 rows, 101.3 MB (61.1 MB table + 25.97 MB + 14.21 MB
  indexes). The page says "Filings since 2015; older ones on
  cal-access.sos.ca.gov".
- **Check against our own `filings` table:** every `(filing_id, amend_id)`
  in `filings` (9,360 rows, all from the 2023-2024 gift cycle) should
  appear here. 9,359 of 9,360 do (99.99%). The one miss is filing
  1025485/0 (filer 1256034, report date 2004-07-10) — it predates the
  2015-01-01 fallback cutoff, exactly the gap the fallback creates.
- No state total exists to compare against; this table has no amounts
  (docs/sections/filing-history-checks.md has the 3 hand-checkable
  numbers: filing counts and newest-filing PDF links for filers 1457476,
  1287846 and 1450001).
## Candidates — built 2026-12-31

- **Tables:** `FILER_LINKS_CD` (390,921 rows) for candidate/committee links;
  `FILER_TO_FILER_TYPE_CD` (707,922 rows) for office/party/district.
  `CAND_ID` on `CVR_CAMPAIGN_DISCLOSURE_CD` is filled on only 0.19% of rows
  and is not used for anything.
- **Amendments:** neither table has them. `FILER_LINKS_CD` is a history of
  link rows, one per `EFFECT_DT`/session; `FILER_TO_FILER_TYPE_CD` is a
  history of a filer's race/party/district, same pattern as `FILERNAME_CD` —
  the newest `EFFECT_DT` row wins (ties: none observed for candidates).
- **Direction (`FILER_LINKS_CD`):** `LINK_TYPE` `12011`/`-12011` both mean
  "candidate controls this committee" — the sign is which side's view the
  row was written from, not a separate relationship (no row appears with
  both signs for the same pair swapped). We do **not** trust `FILER_ID_A` /
  `FILER_ID_B` position: checked across all 13,090 rows with
  `abs(LINK_TYPE)=12011`, 91.7% (12,003) have exactly one side resolving
  (via `filer_xrefs`) to a `filers` row with `filer_type =
  'CANDIDATE/OFFICEHOLDER'` and the other to something else (almost always
  `RECIPIENT COMMITTEE`); that side is the candidate, the other the
  committee. The remaining 8.3% have an unresolved or ambiguous side (both
  candidate, both committee, or a filer id with no `filers` row) and are
  dropped — shown as a gap, not guessed. Confirmed on CASTILLO FOR ASSEMBLY
  2024 (committee `1457476`): the controlling candidate is filer `1445896`
  ("LETICIA CASTILLO"), not `1450001` — `CAND_ID`/naive guesses are wrong
  here, which is why direction is resolved from `filer_type`, not position.
  `12016` (TREASURER, 262,520 rows) and `12015` (ASSOCIATED, 3,391 rows) are
  not candidate-control links and are ignored.
- **Active vs. terminated:** `ACTIVE_FLG` (`Y/T/I/A/S`) does not line up
  cleanly with `TERMINATION_DT` (e.g. 249 `I` rows have a termination date;
  3,038 don't) and is undocumented in the codebook beyond "is the link
  active". We show a link as **terminated** when `TERMINATION_DT IS NOT
  NULL`, **active** otherwise — the one unambiguous signal in the table —
  and always label which. All sessions are shown, labeled by `SESSION_ID`
  (1994–2025 observed); we do not filter to one cycle, since a candidate's
  page should show their committee history.
- **Office/party/district:** `FILER_TO_FILER_TYPE_CD` has a row for 100% of
  the 20,681 `CANDIDATE/OFFICEHOLDER` filers (`RACE`, which we show as
  "office", is filled on all of them too). `F501_502_CD` (the candidate
  intention statement) only covers 7,632 of them (36.9%) and also carries
  address/phone/email columns we never load, so `FILER_TO_FILER_TYPE_CD` is
  the source. Within it, on the newest row per candidate: `PARTY_CD` fills
  14,499 (70.1%), `DISTRICT_CD` fills 14,536 (70.3%) — the rest show "not
  reported", never a blank or a zero. `RACE`/`PARTY_CD`/`DISTRICT_CD` decode
  via `LOOKUP_CODES_CD` (`CODE_TYPE` `30000`, `16000`, `17000`).
- **Counts:** 7,011 of 20,681 candidates (33.9%) have at least one
  resolvable committee link. Of the 2,312 distinct committee filer ids in
  `filings`, 707 (30.6%) have a controlling candidate link and 1,605 don't
  (most are PACs, party committees, ballot measure committees, etc. with no
  controlling candidate to begin with — not a gap in our loading).
- No state summary total exists for this table (no dollar amounts to check
  against a reported figure); the itemized-gift total shown on a candidate's
  committee is the same `contributions`/`filing_totals` figure already
  checked in the Filers/Committees rule above, labeled "itemized gifts we
  loaded, 2023–2024", never "total raised".

## Candidate pages — 2027-01-02

- **Received / Spent / Cash, per committee (candidate page):** `Received` is
  `CalAccess.Candidates.gift_total/1`'s itemized-gift sum (the same query and
  number the committee's own page shows as "Itemized gifts received").
  `Spent` is `CalAccess.MoneyOut.spending_sum/1` (Schedule E only, same rule
  as the committee page's "Itemized spending"), and `Cash` is
  `CalAccess.MoneyOut.latest_cash/1` (the committee's own newest Form 460
  Line 16, same as "Cash on hand, latest filing"). All three use the same
  two-id OR pattern (`filer_id = ?` or via `filer_xrefs`) so a committee
  never disagrees with its own page: checked on committee `1457476`
  (Castillo for Assembly), which shows $10,700.67 received, $1,762.95 spent,
  $3,766.65 cash as of 2023-08-29 on both the candidate page and the
  committee page.
- **Never added together:** a candidate's committees are listed side by
  side, never summed — a committee can transfer money to another committee
  the same candidate controls, so adding them would double-count.
- **Other names on file** (`candidate_names`, from `FILERNAME_CD`): every
  distinct name (upper/trim compared) a `CANDIDATE/OFFICEHOLDER` filer has
  been on file under, other than the filer's current `filers.display_name`.
  702 rows across 648 distinct candidate filers (out of 20,681).
- **Same-name candidates, never merged:** two or more `CANDIDATE/OFFICEHOLDER`
  filers can share the exact same `display_name` (986 distinct names are
  shared by more than one filer id). We never merge them into one page or
  one total — each filer id is its own candidate, shown with its own office
  and committees, with a notice linking to the others on file under that
  name so a reader can tell them apart by office/district.
- **Office ordering on `/candidates`:** statewide offices first (the fixed
  list `GOVERNOR`, `LIEUTENANT GOVERNOR`, `SECRETARY OF STATE`,
  `CONTROLLER`, `TREASURER`, `ATTORNEY GENERAL`, `INSURANCE COMMISSIONER`,
  `SUPERINTENDENT OF PUBLIC INSTRUCTION`, `MEMBER BOARD OF EQUALIZATION`),
  then `STATE SENATE`/`ASSEMBLY`, then every other office by candidate count
  descending, then the gaps `N/A`/`not reported` last, always labeled as
  what the state's own code table vs. a missing code means.

## Candidate committee status and races — 2027-01-02

- **Committee status comes from the committee's own `filers.status` /
  `effect_dt`, never `candidate_links.active`.** `active` only means the
  link row itself has no `TERMINATION_DT` — a candidate can keep a link
  row open for years after the committee closed (e.g. Ma for Supervisor,
  filer `1238185`, closed 2006-03-22 but still shown "active" under the
  old rule). `filers.status` is `'ACTIVE'` or `'TERMINATED'`; when
  `'TERMINATED'`, `effect_dt` is the closing date — checked on all 10,359
  terminated linked committees, where it equals the
  `FILER_TO_FILER_TYPE_CD` termination date in 100% of cases. Anything
  else (other status value, or no `filers` row) shows "status not known",
  never a guess.
- **No reports vs. $0.00:** a committee with zero rows in `filings` for
  the loaded 2023–2024 window shows "No reports for 2023 to 2024", not
  "$0.00" — the two mean different things (no filing found vs. a filing
  that reported zero) and conflating them overstates what we checked.
- **Races** (`candidate_races`, from `F501_502_CD`, the latest amendment
  per statement): office, district, election year/type, and whether the
  candidate accepted voluntary spending limits. Who won or lost each race
  is in no table of the public export — checked `F501_502_CD`,
  `FILER_TO_FILER_TYPE_CD`, `CVR_CAMPAIGN_DISCLOSURE_CD`,
  `FILER_LINKS_CD`, `LOOKUP_CODES_CD` and the codebook — so it is listed
  as a gap on `/status`, never invented.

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
## Money out (spending, contributions made, cash on hand) — built 2026-12-31

- **Tables:** `expenditures` (Schedule E "payments made" and Schedule G
  "payments by agent"), `contributions_made` (Schedule D), `cash_on_hand`
  (Summary Page lines 5/11/12/15/16), all from `EXPN_CD` / `SMRY_CD`.
- **Never joins `filings`:** that table holds only filings that had a gift,
  and 3,723 of 11,719 in-cycle spending filings (31.8%) have no gift at all
  (checked against the cover-page universe below). The filing set is
  derived straight from `CVR_CAMPAIGN_DISCLOSURE_CD` (Form 460/450/461/465
  only), winner = MAX(amend_id) over ALL of a filing's cover rows before
  any other filter -- the same rule `02_classify.sql` uses for RCPT's
  `rcpt_winner`, just applied to CVR's own amend sequence.
- **EXPN_CD's own amendments are superseding, not a diff.** Checked filing
  3157071 (amend 0 through amend 12): each amendment resubmits ALL of the
  filing's Schedule D/E/G rows plus whatever changed (E row count/sum held
  steady for 5 amendments in a row, then jumped -- it never shrank or
  showed a partial diff). Winner = MAX(amend_id) over ALL of a filing's
  `EXPN_CD` rows (its own amend sequence, not the cover's -- `EXPN_CD` has
  no `FILER_ID`, so the cover is only joined in afterward for `filer_id`;
  the two sequences agree for 154,382 of 154,508 filings that have both,
  99.9%).
- **Cycle scope is the FILING's reporting period, not the row's own
  date.** 59.6% of Schedule E rows across all years (checked 2026-12-31)
  have a blank `EXPN_DATE` even though the amount and filing are known --
  including all 8 rows of the hand-verified filing 2827541/1. Filtering by
  row date would load $0 for that filing despite its Schedule E Summary
  Line 1 being $1,762.95; instead a filing counts if `FROM_DATE`/`THRU_DATE`
  overlaps 2023-2024 at all, and every row of that filing's winning
  amendment counts regardless of whether its own date is blank (Schedule D
  only has 10 blank dates out of 5.4M rows, so this mostly affects E/G).
- **MEMO_CODE = 'X' means something different on Schedule D than on
  Schedule E -- checked directly, not assumed, on both (2026-12-31).** On
  Schedule E, `MEMO_REFNO`/`BAKREF_TID` point a memo row at an
  already-counted parent transaction (filing 591479 amend 0) -- a real
  sub-itemization, and excluding it is correct (confirms the same pattern
  the gift pipeline excludes on RCPT). On Schedule D, this does NOT hold:
  every one of the 383 Schedule D memo-`'X'` rows with a `BAKREF_TID` was
  checked against the rest of its own filing, and 0 of 383 match a parent
  row by `TRAN_ID`. They are not sub-itemizations -- they are real,
  separately-reported spending (transfers between committees ("PET"),
  field program expenses, ad buys, "contribution made by sponsor"), and
  the state's own Schedule D Line 1 total usually includes them: filing
  2883627's memo-`'X'` rows alone are $3,876,430.08 of its own reported
  $4,126,430.08 (93.9%). Previously this rule excluded `'X'` on both
  schedules, reasoning from Schedule E's pattern without checking
  Schedule D's own `BAKREF_TID`s -- that was the bug, fixed 2026-12-31 in
  `priv/sections/20_money_out/load.sql`: Schedule D now keeps `'X'` rows,
  Schedule E still drops them. The rare `'Y'`/`'S'`/`'y'` codes (471 rows
  total across D+E) have no meaning in the form text and are excluded on
  both rather than guessed at.
- **Schedule G ("payments by agent") is never added to the spending sum.**
  The Form 460 instructions: "you may disclose the subvendor payments on
  Schedule E or Schedule G" -- i.e. the same payment can legally appear on
  either, never both required, so summing both risks double-counting (1.05M
  of 1.45M G rows carry `G_FROM_E_F = 'E'`, meaning they are explicitly a
  breakdown of an E row). G rows are loaded and shown on the page, never
  summed.
- **Check against SMRY_CD, across every loaded filing:**
  - **Schedule E:** our itemized sum (schedule='E') vs `SMRY_CD`
    `FORM_TYPE='E' LINE_ITEM='1'` ("Payments made this period of $100 or
    more"). 12,541 filings loaded; 12,535 have a matching SMRY row; 12,534
    exact to the cent (**99.99%**). 6 filings have no SMRY Schedule E row
    at all (shown with no SMRY comparison, never a silent $0). The one
    remaining mismatch (filing 2998162, $1,140.56) was not tracked down
    further -- reported, not forced.
  - **Schedule D:** our sum (`contributions_made`) vs `SMRY_CD`
    `FORM_TYPE='D' LINE_ITEM='1'`, recomputed 2026-12-31 after the
    `MEMO_CODE` fix above. 7,672 filings compared, 7,628 exact
    (**99.43%**). Filing 2883627, the worst miss under the old rule (our
    sum $250,000.00 vs their $4,126,430.08), is now exact. The remaining
    44 mismatches run the other way -- our sum now OVER-shoots the
    state's own total, e.g. filing 2969193: our sum $29,917.72 (24
    memo-`'X'` rows, none BAKREF-linked to a parent) vs their reported
    $0.00. This is real filer inconsistency, now checked both ways: some
    filers' own software includes memo-`'X'` Schedule D rows in their
    Line 1 total, some don't, and neither group's memo rows are genuine
    sub-itemizations (0 of 383 BAKREF-matched). There is no single rule
    that reproduces every filer's own total. Until this is resolved
    further, the committee page must show the reported total next to
    ours for Schedule D, the same way the Filings section already does
    for gifts -- **not yet built** (docs/progress.md).
  - Never sum ending cash (Line 16) across filings; never add
    AMOUNT_A ("this period") to AMOUNT_B ("calendar year") on lines 5/11.

**Checker note (2027-01-01):** an independent checker could not reproduce
the exact 11,719-filing count for the CVR-derived spending filing set (got
12,675 using its own re-derivation of the rule); the match rate (31.8% vs
its 32.1%) and the structural conclusion -- that joining `filings` would
silently drop a large minority of spending filings -- both held up. Left as
an open, low-materiality discrepancy rather than re-chased to an exact
match, since it doesn't affect any loaded row or any of the checked totals.

## Schedule D: reported total next to ours (added 2027-01-01)

- Table `schedule_d_totals`, one row per Form 460 filing in the cycle
  (winning amendment only, same `covers_in_cycle` rule as `cash_on_hand`):
  the committee's own Summary Page Schedule D figures from `SMRY_CD`
  (`FORM_TYPE='D'`, Line 1 itemized, Line 2 unitemized, Line 3 total,
  `AMOUNT_A`) next to the sum of the `contributions_made` rows we loaded
  for that same filing. Rule in one sentence: **show the filer's number
  and ours side by side for the same filing, never add them, never pick
  one silently.** A missing Summary line shows as "not reported", never
  $0.00.
- Match rate on the 2026-12-29 export: 12,630 filings have a Schedule D
  Line 1; 12,586 (99.65%) equal our loaded sum to the cent. 44 differ:
  43 where our sum is larger than the reported line ($359,187.00 in
  total, the reported line is $0.00 or far below the rows on the same
  filing, e.g. filing 2969193: reported $0.00, 24 rows loaded summing
  $29,917.72) and 1 where ours is smaller ($1,140.56). Causes are NOT
  established: no PDF has been opened for these 44, so they are shown as
  "differs from the reported itemized line" on the page and left at
  that. Filing 2847258 (reported $172,000.00, 15 rows loaded, match) and
  2883627 (reported $4,126,430.08, 42 rows, match) are the two fixture
  cases.

## Ballot measures — built 2027-01-01 (prompts/20-finish-cal-access.md part 3)

- Source: the committee's own cover page (`CVR_CAMPAIGN_DISCLOSURE_CD`
  `BAL_NUM`, `BAL_NAME`, `BAL_JURIS`, `SUP_OPP_CD`, `ELECT_DATE`) on
  filings we load gifts from, winning amendment only (the one
  `sq.filings` holds). `BALLOT_MEASURES_CD` is unusable for this cycle:
  109 rows, elections 2003-2006, zero after. `BAL_ID` is blank on every
  row we load (0 of 219), so there is no state-assigned key to group on.
- Table `ballot_measure_links`: one row per distinct (committee, number,
  name, place, stance, election) as written. 127 on the 2026-12-29 export
  (219 cover rows, 86 committees).
- Grouping (`group_key`): only when number, place and election are all
  present and clear. Number = 1-3 letters or digits after trimming; place
  = compared case- and whitespace-folded, nothing else (so "Statewide",
  "STATE" and "California" are three groups, not one, and each is marked
  "place is a statewide synonym" for a human); election = present and
  inside the cycle. Never by number alone; never by name similarity.
  Result: 20 groups; 91 links under "Other measures", exactly as written;
  67 carry a `hard_to_decide` reason (the 20 the user asked for are the
  first 20 of that list, docs/progress.md).
- Never a total per measure: one committee can name several measures
  (filer 1268914 names four), so adding committees' gifts would count
  money twice. The page links to each committee instead.
- State totals to compare against: none exist per measure in the export,
  so no match rate. "Not yet checked against official filings."

## Advanced search — built 2027-01-01 (prompts/20-finish-cal-access.md part 4)

- Same rows and rules as donor search: the loaded `contributions` table
  under the filing-period rule; flagged Form 496 gifts appear with their
  label and are in no subtotal (the page has none). The 50 largest matches
  by amount; "there are more than 50" when a 51st exists.
- Donor goes through `donor_fts`, employer through `employer_fts` (new,
  trigram over `ctrib_emp` only), recipient through `filing_name_fts`
  (trigram over the 9,346 cover names in `filings`, then `filing_id`);
  3+ characters, words ANDed. City is the whole name, case-insensitive,
  through `contributions_city_idx`. No LIKE scan ever runs. A first
  version used one four-column trigram table (500 MB): warm it was fine,
  cold on the 512 MB Fly machine "los angeles" timed out (>5 s) and
  "retired" took 967 ms, so it was replaced the same day.
- Amount and date ranges are plain predicates; with no text field the
  query walks `contributions_amount_idx` (amount DESC) and stops at 51.
- No state totals apply to a search result, so no match rate.

## Lobbying — built 2027-01-01 (prompts/22-cleanup-and-lobbying.md part 5)

Section `priv/sections/80_lobbying`: `lobby_payments`, `lobby_filers`,
`lobby_pairs`, `lobby_filings`, `lobby_excluded`. Pages: `/lobbying`,
`/lobbying/firms[/:id]`, `/lobbying/employers[/:id]`.

**Rule, one sentence:** a payment counts when it sits on the winning
amendment of a Form 625 (firm) or Form 635 (employer) whose own reporting
period lies inside 2023-2024; the amount is PER_TOTAL; the firm's and the
employer's statements of the same money are shown side by side and never
added.

Details, each checked on the export:

- **Filings and amendments.** `CVR_LOBBY_DISCLOSURE_CD`, FORM_TYPE F625 or
  F635. Winner = `MAX(AMEND_ID)` per FILING_ID taken from the *cover page*,
  and payment rows count only at that AMEND_ID. In 19 in-cycle filings the
  latest cover has no payment rows and its summary says $0.00: all payments
  were withdrawn. Taking the winner from `LPAY_CD` itself would add
  $227,227.50 that the filer took back. 126 filings have payment rows with
  no cover at all ($2,084,577.68 all-time): excluded, listed on /lobbying.
- **In cycle** = the winning cover's FROM_DATE >= 2023-01-01 and THRU_DATE
  <= 2024-12-31, both readable and in order. Same idea as the approved gift
  rule: the filing's own period decides, not RPT_DATE (which drops Q4-2024
  reports filed in January 2025 and pulls in Q4-2022). Periods that cross
  an edge (78 filings, $1,864,936.46) or are inverted or unreadable (158
  filings, $4,776,018.18, mostly typo years like 1/1/2103) are excluded
  and counted on /lobbying under "Left out".
- **Amount** = `PER_TOTAL` parsed as a decimal. `CUM_TOTAL` is
  session-to-date and never summed. `FEES_AMT + REIMB_AMT + ADVAN_AMT`
  disagrees with PER_TOTAL on 562 in-cycle rows and the components are the
  wrong side (filing 2981817: FEES_AMT 114,000,000.00 vs PER_TOTAL
  114,000.00). 2 in-cycle rows have a non-numeric PER_TOTAL (shifted
  columns) and count as $0.
- **MEMO_CODE 'Y' rows are counted.** The CAL format labels the field
  "Memo Amount? (Date/Amount are informational only)" and uses Y/N here,
  not the X that marks a sub-itemization on campaign schedules. 10,350 of
  10,357 'Y' rows carry a MEMO_REFNO: a text memo is attached. Checked
  against each filing's own summary line (SMRY_CD F625P2 / F635P3B line 0):
  the sum *including* Y matches on 1,398 of 1,562 F625 filings that have
  Y rows, excluding on 31; on F635, 1,135 of 1,140 vs 72. In cycle, Y rows
  are $14,679,493.69.
- **Who is who.** Firm = FILER_ID of an F625 cover; employer = FILER_ID of
  an F635 cover; display name = FILER_NAML on the latest in-cycle cover.
  The counterparty on both schedules is `EMPLR_NAML` (EMPLR_ID is blank on
  every F635P3B row but 3 all-time). A counterparty name is resolved to a
  filer id only when its folded form (upper, trim, collapse spaces) equals
  a folded FILER_NAML that exactly one in-cycle F625/F635 filer used on its
  own cover pages. Nothing looser: "WEIDEMAN GROUP" and "WEIDEMAN GROUP,
  INC." stay apart.
- **Match test** = per (firm, employer, FROM_DATE, THRU_DATE): the F625P2
  sum vs the F635P3B sum, to the cent. Result on the 2026-12-29 export:
  18,138 of 47,446 employer-firm quarters agree (38.2%); 3,293 of 7,776
  pairs have both sides. Largest misses are the same payment placed in
  neighbouring quarters (CATALYST / CALIFORNIA BUSINESS ROUNDTABLE,
  $120,000: filings 2852706/2852575 vs 2883423/2881759) and spelling.
- **Duplicate filings** (same filer, form and period under two FILING_IDs
  instead of an amendment): 21 groups, 42 filings, $1,235,849.80. Kept as
  filed; not de-duplicated.
- **Numbers (2026-12-29 export):** F625P2 34,632 rows on 3,083 filings,
  $633,341,243.35; F635P3B 32,795 rows on 27,765 filings, $609,343,332.89.
  419 firms and 3,865 employers with at least one payment row. Payment rows
  add up to the filing's own summary line on 3,063 of 3,092 F625 and
  27,072 of 27,788 F635 filings (checker's count).
- **Independent check.** A separate agent computed the same things from
  the raw Parquet with its own SQL before this section was written. Top 5
  firms, top 7 employers and the largest pair agree to the cent. The only
  difference: the checker let 36 filings with inverted periods (typo years,
  e.g. 1/1/2103 to 3/31/2013) through its date test, adding 56 rows and
  $852,386.20; this build excludes them as unreadable. The checker's own
  "bad dates" note flagged inverted periods, so the rule here follows it.
- **Not loaded:** Form 615 (lobbyist), Form 645 (payers), lobbying expenses
  and gifts (LEXP_CD, LOTH_CD, LATT_CD), lobbyist contributions to
  candidates. The registry tables only hold SESSION_ID 1999.


## Explore lists — built 2027-01-01 (prompts/21-explore-by-clicking.md)

Section `priv/sections/60_explore`: `donor_groups`, `committee_totals`,
`city_totals`, `employer_totals`, all derived from the already-classified
`contributions` table, so the gift rules apply by construction.

- Everything is "itemized gifts we loaded, 2023-2024". Clean gifts only;
  flagged Form 496 gifts are counted (`flagged_count`) but in no total.
- Donor groups are exact `(ctrib_naml, ctrib_namf, ctrib_city, ctrib_emp)`
  as written, same as donor search. No merging of spellings; the pages say
  one donor may appear more than once.
- `committee_totals` is one row per filer of a campaign-disclosure filing,
  named by the cover name of its latest loaded filing. "Surprise me" picks
  only from rows with `gift_count > 0`, so it can only land on a committee.
- City totals group on `lower(trim(city))`, displayed as the most common
  spelling. Employer totals likewise; `is_placeholder = 1` for blank, None,
  N/A, NA, N.A., Retired, Not employed, Unemployed, Not applicable,
  Homemaker. Those are listed separately, never as employers.
- Money passed between committees can appear twice (once as a gift to the
  middle committee, once to the final one); the pages say so.
- Not yet checked against official filings.


## Contributor committee IDs — built 2027-01-02 (prompts/25, part A3)

Section `priv/sections/05_contributor_ids`: `contributor_ids(contribution_id,
cmte_id, filer_id)`, one row per loaded gift whose RCPT_CD row has a CMTE_ID.

- **Source:** `RCPT_CD.CMTE_ID`, the ID the filer typed for a contributor that
  is itself a committee. Taken from the same RCPT_CD row the gift came from
  (joined on filing id, amendment, form, line item, transaction id -- exactly
  one row per gift, or the build halts). No amendment rule of its own: the
  gift row already is the winning amendment.
- **Counts:** filled on 47,063 of 1,147,591 loaded gifts (4.1%). By entity
  code: COM 32,374 of 32,947, SCC 9,999 of 10,062, PTY 2,850 of 2,853,
  RCP 564 of 572, OTH 986 of 185,115, IND 290 of 916,042.
- **Resolution:** 19,667 match `filers.filer_id` directly; 26,607 more match
  through the state's own `FILER_XREF_CD` (old 6-digit id -> current 7-digit
  id); 789 (303 distinct ids) match nothing we have -- mostly federal FEC
  ids like `C00401224` (ActBlue), plus 40 rows whose field is a lone comma.
- **Shown:** as filed. Linked to `/committees/<filer_id>` when it resolves;
  plain text when it doesn't; nothing when blank. Never guessed from a name.
- **Known limit:** a filer can type the wrong id. In a random 10, one row
  (filing 2827100, tran INC7, "California American Council of Engineering
  Companies PAC", CMTE_ID 990462) resolves through the xref table to
  1076049, California Mortgage Association PAC. The link goes where the
  state's registry says the id goes. A word-overlap check agrees with the
  donor name on 95.7% of direct matches and 76.9% of xref matches (xref
  "misses" are mostly renamed committees: 741666 California Democratic Party
  -> Democratic State Central Committee; 760231 Consumer Attorneys of
  California -> California Trial Lawyers PAC).
- Gift totals untouched: 1,147,591 rows / $1,629,632,126.89 before and after
  the build, 1,147,287 / $1,625,966,652.21 clean.
