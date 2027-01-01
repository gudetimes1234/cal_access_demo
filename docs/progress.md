# Progress log (for whoever picks this up next)

Goal: every section in docs/parity.md built, tested and live, or a written
reason why not. Lead decides rules, merges and deploys; builders work one
section each in worktrees; a different agent checks each builder's numbers.

## Done
- Shared foundation (2026-12-31, on main): section plumbing
  (`priv/sections/`, `mix calaccess.build_section`, build lock), `filers` +
  `filer_xrefs` tables, `CalAccess.Paging`, `money/1` formatting,
  docs/sections.md (the builder contract), docs/decisions.md.
- **Late filings** (branch `section/late-filings`, not yet merged):
  `/late` (497/496/498, tabbed, newest first) and the "Late filings"
  block on `/committees/:filer_id`. Rule + checks in docs/rules.md
  ("Late filings") and docs/sections/late-filings-checks.md. Build: 6.9s,
  86,156+6,031+2,447 rows, 18 MB added to the file (399.3 MB total). 53
  tests pass. Awaiting a checker before merge.

## Done (merged to main)
- `section/filing-history` — 871,993 filing rows, 2015+ only (all-years was 238.9MB). Checker CONFIRMED (2 cosmetic wording fixes applied).
- `section/candidates` — 12,003 candidate-committee links, 20,681 candidates. Checker CONFIRMED (1 checker-packet wording fix applied; one line wired into /candidates/:id at merge time: the shared filing-history component).
- `section/late-filings` — 86,156 F497, 6,031 F496, 2,447 F498 rows, /late + a LiveComponent block on the committee page. Checker CONFIRMED every numeric claim independently, no fixes needed.

## Done (merged to main), continued
- `section/money-out` — 513,749 spending rows (99.99% match vs SMRY_CD across all
  12,541 filings), 312,300 contributions-made rows (99.49% match across 7,658
  filings), 14,494 cash-on-hand rows. Checker CONFIRMED the data; found two wrong
  dollar figures in the builder's own docs (not the data) for one example, fixed
  before merge.

All 4 sections from this epic's first wave are merged, rebuilt (file 622.1 MB) and
deployed. Verified live on https://cal-access-demo.fly.dev: /status shows every
Campaign finance row except ballot measures Built; /committees/1457476 shows
spending, contributions made, cash on hand, filing history and late filings
together; /candidates, /filings/:id, /late all load correctly. One cosmetic
bug found live (a blank EXPN_DATE rendered "$X on  to Payee") and fixed same
session (f9711e2), redeployed and reverified.

## Not started (docs/parity.md "Not built" / "Need a look")
Ballot measures, advanced search, the whole lobbying tree, major
donors/slate mailers/parties (classification question, not yet built),
raw data download page, cross-section search. None of these were in this
wave's build order.

Each builder writes docs/rules.md (its rule), docs/sections/<name>-checks.md (checker packet) and fixture rows.
Deployed and verified live on https://cal-access-demo.fly.dev 2027-01-01: /status shows
3 of 4 sections Built; /candidates/1445896 (Castillo) shows her 4 committees and
Candidate Intention filings; /filings/1287846 (ActBlue) loads its 658-filing history;
/late shows the Form 497/496/498 feed; /committees/1457476 shows the candidate link,
filing history and late-filings block, all correctly excluded from the gift subtotal;
donor search ("frank nelson") still works unchanged.

Next for the lead: money-out checker running (its numbers: 99.99% match on spending vs
SMRY_CD across all 12,541 filings, 99.49% on contributions made across 7,658, gift
totals unchanged); merge once confirmed, rebuild + deploy once more, update /status.

## Parked
- **Every year back to 1999** — estimate only, per the brief (docs/decisions.md #5): the file would pass 2 GB.

## How to continue
1. `git log --oneline -20` and `git worktree list` for in-flight branches.
2. Each section's state is in docs/sections/<name>-checks.md (builder
   packet) and docs/rules.md (its rule). A section is done when it is on
   main, in the live file, and listed Built on /status.
3. Full rebuild: `mix calaccess.build_sqlite --zip <backup zip>`; deploy:
   `fly deploy --remote-only --ha=false --vm-memory 512 --yes`.
