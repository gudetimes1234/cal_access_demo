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
- **MEMO_CODE = 'X' rows are excluded** from the spending/contributions-made
  sums on both schedules -- checked directly on Schedule E (filing 591479
  amend 0: `MEMO_REFNO`/`BAKREF_TID` point a memo row at an already-counted
  parent transaction, several `AMOUNT`s NULL) -- the same sub-itemization
  pattern the gift pipeline excludes on RCPT, confirmed independently here
  rather than assumed. The rare `'Y'`/`'S'`/`'y'` codes (471 rows total
  across D+E) have no meaning in the form text and are excluded too rather
  than guessed at.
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
    `FORM_TYPE='D' LINE_ITEM='1'`. 7,658 filings loaded; 7,644 compared;
    7,605 exact (**99.49%**). The ten biggest misses are all the same
    pattern: a committee whose Schedule D rows are ALL (or nearly all)
    `MEMO_CODE='X'`, where the committee's own Line 1 total still counts
    them (e.g. filing 2883627: our sum $250,000.00 vs their $4,126,430.08 --
    every row but one is memo'd). This is the opposite of what Schedule
    E's memo convention means, and is NOT applied consistently by filers:
    filing 2969193's 24 memo'd D rows are correctly excluded from a Line 1
    of $0. Kept the single Schedule-E-consistent rule (exclude `'X'`) on
    both schedules rather than special-casing D to chase the match rate --
    the mismatches are filer inconsistency, not an ingest bug.
  - Never sum ending cash (Line 16) across filings; never add
    AMOUNT_A ("this period") to AMOUNT_B ("calendar year") on lines 5/11.

**Checker note (2027-01-01):** an independent checker could not reproduce
the exact 11,719-filing count for the CVR-derived spending filing set (got
12,675 using its own re-derivation of the rule); the match rate (31.8% vs
its 32.1%) and the structural conclusion -- that joining `filings` would
silently drop a large minority of spending filings -- both held up. Left as
an open, low-materiality discrepancy rather than re-chased to an exact
match, since it doesn't affect any loaded row or any of the checked totals.
