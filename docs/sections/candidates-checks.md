# Candidates — checker packet

## The rule, in words

Two source tables, neither has amendments:

1. **`candidate_links`** (from `FILER_LINKS_CD`, 390,921 rows, filtered to
   `abs(LINK_TYPE) = 12011` — "candidate controls this committee" / its
   mirror "controlling candidate"). We do **not** trust `FILER_ID_A`/`B`
   position: whichever side resolves (through `filer_xrefs`) to a `filers`
   row with `filer_type = 'CANDIDATE/OFFICEHOLDER'` is the candidate, the
   other side the committee. Rows where that test doesn't pick exactly one
   side are left out (8.3% of the 13,090 candidate-link rows). A link shows
   **terminated** when `TERMINATION_DT IS NOT NULL`, else **active**; all
   `SESSION_ID`s are shown, labeled.
2. **`candidates`** (from `FILER_TO_FILER_TYPE_CD`, newest `EFFECT_DT` row
   per filer — same pattern as `FILERNAME_CD`) for office (`RACE`), party
   (`PARTY_CD`), district (`DISTRICT_CD`), decoded via `LOOKUP_CODES_CD`
   (`CODE_TYPE` 30000 / 16000 / 17000 respectively). Missing values show
   "not reported".

The itemized gift total shown per committee on a candidate's page is the
exact `contributions`/`filings` query `CalAccess.Filers.committee/2` uses
for its own `clean_total` (sum of `amount_cents` where
`unmatched_496_in_period = 0 AND possible_duplicate_496 = 0`, joined
through `filings`, matching either the canonical committee filer id or any
legacy xref id that maps to it) — labeled "Itemized gifts we loaded,
2023–2024", never "total raised".

## Raw tables, row counts

- `FILER_LINKS_CD`: 390,921 rows total; 13,090 with `abs(LINK_TYPE) = 12011`.
- Resolvable (exactly one side is `CANDIDATE/OFFICEHOLDER`): 12,003 rows
  (91.7%) → loaded into `candidate_links`.
- `FILER_TO_FILER_TYPE_CD`: 707,922 rows; covers 20,681/20,681 (100%) of
  `CANDIDATE/OFFICEHOLDER` filers. `PARTY_CD` fills 14,499 (70.1%),
  `DISTRICT_CD` fills 14,536 (70.3%), `RACE` fills 100% — all loaded into
  `candidates` (20,681 rows).
- 7,011 of 20,681 candidates (33.9%) have ≥1 resolvable committee.
- Of the 2,312 distinct committee filer ids in `filings`, 707 (30.6%) have a
  controlling candidate link and 1,605 (69.4%) don't (mostly PACs, party
  committees and ballot-measure committees, which have no controlling
  candidate at all — not a gap in loading).
- No state summary total exists for `FILER_LINKS_CD`/`FILER_TO_FILER_TYPE_CD`
  (no dollar amounts); nothing to compute a match rate against here.

## Three numbers for a human to check

1. **Committee filer 1457476** (CASTILLO FOR ASSEMBLY 2024; LETICIA),
   controlling candidate filer 1445896 (LETICIA CASTILLO), `LINK_TYPE`
   12011, session 2023, terminated 2025-06-25.
   PDF: https://cal-access.sos.ca.gov/PDFGen/pdfgen.prg?filingid=2827541&amendid=1
   — page 1 (cover page), "Committee controlled by candidate" box — should
   print **LETICIA CASTILLO**.
2. **Committee filer 1458131** (BRUCE-LANE FOR ASSEMBLY 2024), controlling
   candidate filer 1439276 (KRISTIE BRUCE-LANE), session 2023, terminated
   2025-01-18 link (`TERMINATION_DT` is set, so per this section's own rule
   this is terminated, not active).
   PDF: https://cal-access.sos.ca.gov/PDFGen/pdfgen.prg?filingid=2971166&amendid=0
   — page 1 (cover page), "Committee controlled by candidate" box — should
   print **KRISTIE BRUCE-LANE**.
3. **Committee filer 1459429** (BECKLES FOR STATE SENATE 2024; JOVANKA),
   controlling candidate filer 1396342 (JOVANKA BECKLES), session 2023.
   PDF: https://cal-access.sos.ca.gov/PDFGen/pdfgen.prg?filingid=2895012&amendid=2
   — page 1 (cover page), "Committee controlled by candidate" box — should
   print **JOVANKA BECKLES**.

All three `(filing_id, filer_id)` pairs above were confirmed directly
against `tmp/sections/candidates.sqlite3`'s `filings` table before writing
this packet. Note: `candidate_links` spans every session back to 1994, but
`filings` only covers the 2023–2024 cycle, so a link from an earlier
session (e.g. ROGER A. LA PLANTE's two committees, both terminated before
2023) has no PDF to check here even though the link itself is real — that
candidate's committees list still shows the link, just with no filings
section to point at on the committee page.
