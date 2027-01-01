# Progress log (for whoever picks this up next)

Goal: every section in docs/parity.md built, tested and live, or a written
reason why not. Lead decides rules, merges and deploys; builders work one
section each in worktrees; a different agent checks each builder's numbers.

## Done
- Shared foundation (2026-12-31, on main): section plumbing
  (`priv/sections/`, `mix calaccess.build_section`, build lock), `filers` +
  `filer_xrefs` tables, `CalAccess.Paging`, `money/1` formatting,
  docs/sections.md (the builder contract), docs/decisions.md.

## Running (started 2026-12-31 evening, four Sonnet builders in parallel, one worktree + branch each)
- `section/candidates` — /candidates, /candidates/:id via FILER_LINKS_CD (12011 / -12011)
- `section/money-out` — EXPN_CD spending + Schedule D contributions made + SMRY_CD cash on hand, on the committee page
- `section/filing-history` — every filing per filer (all years if < 150 MB), /filings/:id + committee block
- `section/late-filings` — S497/S496/S498, /late + committee block
Each builder writes docs/rules.md (its rule), docs/sections/<name>-checks.md (checker packet) and fixture rows.
Next for the lead: a different agent checks each builder's numbers from the rule + raw data, then merge gate (docs/sections.md), full rebuild, deploy, /status.

## Parked
- **Every year back to 1999** — estimate only, per the brief (docs/decisions.md #5): the file would pass 2 GB.

## How to continue
1. `git log --oneline -20` and `git worktree list` for in-flight branches.
2. Each section's state is in docs/sections/<name>-checks.md (builder
   packet) and docs/rules.md (its rule). A section is done when it is on
   main, in the live file, and listed Built on /status.
3. Full rebuild: `mix calaccess.build_sqlite --zip <backup zip>`; deploy:
   `fly deploy --remote-only --ha=false --vm-memory 512 --yes`.
