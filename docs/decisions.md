# Decisions made without asking

Ordered newest first. Each one picked the safer option: show less, never
guess a number, never spend money. Reverse any of them by saying so.

1. **The "Late filings" block on a committee page is a `Phoenix.LiveComponent`,
   not a plain function component**, so it can page itself (ActBlue
   California alone has 4,882 late contribution rows -- one static page
   would have hidden nearly all of them). `AGENTS.md` says to avoid
   `LiveComponent`s absent a strong reason; the reason here is the
   section brief's own constraint -- the block must live in its own
   module with exactly one line added to `CommitteeLive`'s template
   (money-out and filing-history are editing that same file concurrently)
   -- and only a `LiveComponent` can hold its own `handle_event` for
   paging without adding clauses to `CommitteeLive` itself.
2. **Treasurers and "payment to influence" rows are not loaded into `filers`.**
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
4. **The GitHub Actions Fly deploy workflow is gone from the repo for good**
   (`.github/workflows/fly-deploy.yml`, now in .gitignore). It was committed
   by mistake with the foundation commit on 2026-12-31, ran once on push, and
   failed on its own (the data file is never in the checkout, so the Docker
   COPY fails). The live image was not touched. Deploys stay manual, by the
   lead, with the file built locally.
5. **"Every year back to 1999" is parked at the estimate stage, not built.**
   RCPT_CD has 20,604,444 rows across 1999–2026; the 2023–2024 cycle is
   1,635,187 of them (7.9%) and produces a 326 MB file (contributions + its
   indexes + the trigram FTS ≈ 305 MB of that). Scaling linearly, all years ≈
   3.9 GB of SQLite for gifts alone, 2015–2026 ≈ 2.2 GB: both past the 2 GB
   limit, so no build. Load time for the full build was not measured in this
   session (write "not measured", not a guess). Fly cost does not change with
   file size at 512 MB RAM (≈ $3.19/month if never asleep, same as now), but
   the image would be 4 GB. The cheapest meaningful expansion is the
   **2025–2026 cycle alone** (3,129,558 raw rows, ~1.9× the current cycle →
   ≈ 620 MB file), which is also the data visitors most want; it is a one-line
   change of `--cycle` plus a rebuild, waiting for the user's yes.
3. **Dates stay ISO (`2024-09-13`)** everywhere rather than the state site's
6. **Dates stay ISO (`2024-09-13`)** everywhere rather than the state site's
   `9/13/2024`; one format, sortable, no locale guessing.
4. **Filing history loads filings since 2015-01-01 only, not every year.**
   All years was tried first: `filing_history_entries` plus its two
   indexes measured 238.9 MB, over the 150 MB section budget. The
   2015-01-01 fallback (docs/rules.md "Filing history") brings it to
   101.3 MB, 871,993 of 2,127,867 rows. The page says so ("Filings since
   2015; older ones on cal-access.sos.ca.gov") rather than showing an
   undercount as if it were complete. Reversible by dropping the
   `WHERE filing_date >= '2015-01-01'` filter in
   `priv/sections/30_filing_history/load.sql` if the budget is ever
   raised.
5. **`FILER_FILINGS_CD` rows with `STMNT_TYPE` 'LOG'/'LOG/AMENDMENT' are
   not loaded into filing history.** 838,583 such rows exist; only 72 have
   any matching row in `CVR_CAMPAIGN_DISCLOSURE_CD`. They are internal
   index bookkeeping, not filings with content a visitor would recognize.
   Reversible by dropping the `STMNT_TYPE NOT IN ('10005','10006')` filter
   in the same `load.sql`.
6. **Schedule D now keeps `MEMO_CODE='X'` rows; Schedule E still drops
   them.** The original section copied Schedule E's exclusion rule onto
   Schedule D without checking Schedule D's own `BAKREF_TID`s. Checked
   2026-12-31: 0 of 383 Schedule D memo-`'X'` rows with a `BAKREF_TID`
   match a parent row in the same filing, so they are not
   sub-itemizations. Fixed in `priv/sections/20_money_out/load.sql`;
   fixes filing 2883627 from 94% short to exact, but the match rate
   against `SMRY_CD` stays ~99.4% because some filers exclude their own
   memo-`'X'` rows from their reported total and some don't (docs/rules.md
   "Money out"). Reversible by re-adding `AND coalesce(memo_code,'0')<>'X'`
   to the Schedule D branch of `expn_final`.
7. **Site renamed "CalAccess unofficial"**, with a persistent top nav
   (Donors/Candidates/Late filings/Status) in `root.html.heex`. The old
   name, "CalAccess donor search", undersold what the site now covers.
8. **The `FLY_API_TOKEN` GitHub Actions secret is still on the repo** even
   though the workflow that used it was deleted twice this session
   (`gudetimes1234/cal_access_demo`, checked by name only, value never
   read). It has no workflow left to use it. Recommend the user remove it
   from the repo's Settings -> Secrets, since nothing here can weaken a
   security control someone else manages.
