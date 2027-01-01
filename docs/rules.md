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
