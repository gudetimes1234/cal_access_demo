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
