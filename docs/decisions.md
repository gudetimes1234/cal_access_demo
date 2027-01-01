# Decisions made without asking

Ordered newest first. Each one picked the safer option: show less, never
guess a number, never spend money. Reverse any of them by saying so.

1. **Expense codes (Schedule E/G `EXPN_CODE`) are decoded with a fixed list
   copied from the Form 460 instructions, not `LOOKUP_CODES_CD`.** The
   brief assumed that table held them; checked 2026-12-31 and it has zero
   rows for any of the 26 standard codes (`CMP`, `OFC`, ... ) -- it only
   covers filer types, correspondence statuses and the like. Showing the
   raw code unlabeled when it's not one of the 26 known ones (many
   `EXPN_CODE` values are garbage, e.g. `.CT`, `Tor`) is the safer choice
   over guessing a label.
2. **Schedule D (`contributions_made`) is its own table, not folded into
   `expenditures`.** Recipients are committees/candidates, not payees, and
   the shape (support/oppose, recipient committee id) differs enough that
   sharing a table would mean mostly-NULL columns either way.
3. **Schedule G rows are stored in `expenditures` (schedule='G') and shown
   on the page, but never added into the spending sum** -- see
   docs/rules.md "Money out"; the Form 460 instructions say a subvendor
   payment is disclosed on E *or* G, never required on both.
4. **Treasurers and "payment to influence" rows are not loaded into `filers`.**
   FILERNAME_CD has 155,569 TREASURER/RESPONSIBLE OFFICER rows -- private
   individuals named on someone else's filing, not anyone a visitor looks up --
   and 2,797 PAYMENT TO INFLUENCE rows. Leaving them out cut `filers` from
   350,746 to 193,910 rows (and the file by 30 MB). Reversible in one line of
   `priv/sections/00_filers/load.sql`.
5. **Committee URLs keep the id that appears in the filing data** (the
   `FILER_ID` on the cover page), even when it is a legacy XREF id, because
   that is the id every gift row already carries. Names are resolved through
   `filer_xrefs` to the canonical record. 176 of 20,802 cover-page filer ids
   (0.8%) resolve to neither and keep the cover-page name.
6. **Dates stay ISO (`2024-09-13`)** everywhere rather than the state site's
   `9/13/2024`; one format, sortable, no locale guessing.
