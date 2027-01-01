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
