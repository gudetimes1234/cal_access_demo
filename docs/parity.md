# Parity with cal-access.sos.ca.gov

What a visitor can look up on the real Cal-Access site, matched against what
this project builds. "Matched" means the same lookup is possible here, not
that the page looks the same — see `CLAUDE.md`/the project prompts: we never
copy the state site's design.

Status values:
- **Built** — live on the public site today.
- **Partial** — some of the fields or some of the rows; the gap is named.
- **Not built** — the raw data exists in the export but nothing reads it yet.
- **Not in export** — `dbwebexport.zip`'s 80 tables have no matching table;
  would need its own research before it could even be scoped.
- **Need a look** — the real site blocks automated crawling (never worked
  around here); someone needs to open the page and describe it before we can
  say what it needs.

Source data note: every table below is in the 2023-2024 cycle's
`dbwebexport.zip`, confirmed directly against the zip's own file listing and
a sample of real rows, not guessed from the codebook alone. "Unused" means
the table is already sitting in the Parquet lake, not that it's missing.

## Campaign finance

| Section / page | What it needs | Status |
|---|---|---|
| Donor search (type a name, see their gifts) | `RCPT_CD`, `CVR_CAMPAIGN_DISCLOSURE_CD` | **Built** |
| Committee page — contributions received, itemized | same as above | **Built** |
| Committee page — reported totals (Schedule A/C lines 1-3, "as reported") | `SMRY_CD` | **Built** |
| Committee page — cash on hand, loans, other summary-page lines | `SMRY_CD` (other line items) | **Built** — per filing, this-period and calendar-year kept separate, never summed across filings. |
| Committee page — contributions made (this committee giving to others) | `EXPN_CD` Schedule D — **not** `RCPT_CD` read backwards; got its own amendment-behavior check and its own filing set (derived from `CVR_CAMPAIGN_DISCLOSURE_CD`, not joined to `filings`, since 31.8% of spending filings have no gift row) | **Built** — 99.49% match vs `SMRY_CD`'s own Schedule D total, across all 7,658 loaded filings. |
| Committee page — expenditures made (spending) | `EXPN_CD` (3.16 GB, the largest table after `RCPT_CD`) | **Built** — Schedule E itemized, 99.99% match vs `SMRY_CD` across all 12,541 loaded filings; Schedule G (payments by agent) shown separately, never summed in. |
| Committee filing history — every filing, every form type | `FILER_FILINGS_CD` | **Built** — filings since 2015-01-01 only; all years measured 238.9 MB, over the 150 MB section budget. See `/filings/:filer_id` and the committee page. |
| Candidate page | `FILERNAME_CD`, `FILER_TO_FILER_TYPE_CD` | **Built** — `/candidates` (search, browse by office/district) and `/candidates/:filer_id`: office/party/district, other names on file, committees controlled (received/spent/cash, never summed), and a same-name notice when another candidate filer shares the display_name. Same-name candidates are always kept as separate pages, never merged. |
| Candidate ↔ committee linkage | `FILER_LINKS_CD` — **not** `CAND_ID` on the cover page, which is 0.19% filled (1,402 of 727,757 rows) | **Built** — direction resolved via `filer_type`, not `FILER_ID_A`/`B` position (91.7% of `abs(LINK_TYPE)=12011` rows resolve). See docs/rules.md "Candidates". |
| Late contributions ≥$1,000 (Form 497) | `S497_CD` (249 MB) | **Built** — `/late` and the committee page's Late filings block. 86,156 2023–2024 rows loaded. |
| Late independent expenditures made (Form 496) | `S496_CD` — also still used internally to decide whether an F496P3 gift row is a duplicate of a later F460 gift | **Built** — 6,031 rows loaded. |
| Late independent expenditures received (Form 498) | `S498_CD` | **Built** — 2,447 rows loaded. |
| Ballot measures — for/against committees, totals | `BALLOT_MEASURES_CD` (17 KB — names/dates only; totals still come from the committees' own `RCPT_CD`/`SMRY_CD`) | **Not built** |
| Major donors, slate mailers, parties | same committee/filer tables above, under a different `FILER_TO_FILER_TYPE_CD` type | **Need a look** — haven't confirmed how the real site treats these differently from an ordinary committee |
| Behested payments | No table in this zip's 80 matches it | **Not in export** |
| Advanced search (name, employer, city, amount, date, recipient) | `NAMES_CD` for the name index; the rest are columns already in `RCPT_CD` | **Not built** — donor search today only matches the donor's own name |

## Lobbying (a separate tree on the real site)

| Section / page | What it needs | Status |
|---|---|---|
| Lobbyist / firm / employer registry | `LOBBYIST_FIRM1/2/3_CD`, `LOBBYIST_EMPLOYER1/2/3_CD`, `LOBBYIST_FIRM_EMPLOYER*_CD` | **Not built** |
| Lobbying disclosure filings | `CVR_LOBBY_DISCLOSURE_CD` (217 MB) | **Not built** |
| Payments to/from lobbying firms | `LPAY_CD` (139 MB), `LEXP_CD` (45 MB), `LOTH_CD`, `LATT_CD` | **Not built** |
| Lobbyist contributions to candidates | `LOBBYIST_CONTRIBUTIONS1/2/3_CD` | **Not built** |

## Site mechanics (not a data section)

| Thing | Status |
|---|---|
| Raw data download | **Not built** as a site feature — the zip itself is the raw download, linked from the footer |
| Search across all sections at once | **Not built** — would only make sense once more sections exist |

## What's next

See the epic's steps on the tsk board (T504) for build order: candidates,
then spending/cash-on-hand, filing history, late filings, ballot measures,
lobbying, advanced search — each shipped and checked separately, with an
explicit stop before any step that would push the SQLite file past 2 GB or
raise the Fly cost.
