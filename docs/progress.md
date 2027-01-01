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

## Running
- (none yet)

## Parked
- (none yet)

## How to continue
1. `git log --oneline -20` and `git worktree list` for in-flight branches.
2. Each section's state is in docs/sections/<name>-checks.md (builder
   packet) and docs/rules.md (its rule). A section is done when it is on
   main, in the live file, and listed Built on /status.
3. Full rebuild: `mix calaccess.build_sqlite --zip <backup zip>`; deploy:
   `fly deploy --remote-only --ha=false --vm-memory 512 --yes`.
