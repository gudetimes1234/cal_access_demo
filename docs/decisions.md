# Decisions made without asking

Ordered newest first. Each one picked the safer option: show less, never
guess a number, never spend money. Reverse any of them by saying so.

1. **Treasurers and "payment to influence" rows are not loaded into `filers`.**
   FILERNAME_CD has 155,569 TREASURER/RESPONSIBLE OFFICER rows -- private
   individuals named on someone else's filing, not anyone a visitor looks up --
   and 2,797 PAYMENT TO INFLUENCE rows. Leaving them out cut `filers` from
   350,746 to 193,910 rows (and the file by 30 MB). Reversible in one line of
   `priv/sections/00_filers/load.sql`.
2. **Committee URLs keep the id that appears in the filing data** (the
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
   `9/13/2024`; one format, sortable, no locale guessing.
