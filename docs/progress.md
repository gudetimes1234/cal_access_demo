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

## 2026-12-31 (later): parity gap-fixing pass
User audit of the 4 live sections found real issues, in order of size:
1. **Gift date vs filing period (item 1/3, not yet fixed — needs the
   user's yes):** filing 2707687 is a real 2022 filing that leaked into
   the 2023-2024 active run because ONE of its 353 rows has a mistyped
   2023 date; filing 2894784 is missing a real $1,500 gift dated 2022 by
   typo. Two candidate fixes were simulated against the raw Parquet and
   BOTH have a real failure mode:
   - "Trust the filing's own cover period instead of the gift's date":
     some `CVR_CAMPAIGN_DISCLOSURE_CD` `THRU_DATE` values are themselves
     corrupted to far-future garbage years (2047, 2103, 2999, 3016),
     which would pull genuinely old (2000-2017) gifts into 2023-2024.
   - "If a filing has ≥1 row dated in-cycle, rescue its other rows
     regardless of their own date": this is what drags filing 2707687's
     ~$121K of real 2022 money in, via the single typo'd row.
   Net dollar change either way is small (~$1.6M-2.7M against a
   $1.63B total) but the user has NOT said which of these (or a third,
   bounded option) to apply. **Held.**
2. **Schedule D `MEMO_CODE='X'` rule was wrong (item 4) — fixed.** See
   docs/decisions.md #6, docs/rules.md "Money out". Not yet built:
   showing the SMRY-reported Schedule D total next to ours on the
   committee page (the user's "until it's settled" requirement) — this
   needs a new table in `priv/sections/20_money_out/load.sql` plus a
   template block, same shape as the existing Filings-section SMRY
   comparison. Next concrete step for whoever picks this up.
3. **Gift Schedule A/C match rate, item 2 (computed, not yet re-run after
   fix 1 lands):** of 10,709 (filing, schedule) pairs with both a real
   reported total and ≥1 loaded row, 10,669 exact (99.63%), 40 mismatched,
   net +$262,442.02 (they report more than we loaded). Separately: one
   filing (2707687, see above) loaded $0 on Schedule A despite a
   $115,667.77 reported total, because every one of its real rows is
   dated outside the cycle (correctly, since the filing itself is a 2022
   filing) -- this is the same root cause as item 1/3, not a new bug.
4. **Filing 3010063's "two totals" (item 5) — not a bug, explained.**
   $9,789.08 (cash-on-hand block, SMRY F460 Line 5) = $9,664.08 (itemized
   Schedule A+C, the Filings/Itemized-gifts sum) + $125.00 (Schedule B1
   loans received, which nothing on this site loads). Added a one-line
   note to the Cash on hand section explaining the gap.
5. **False zeros (item 6) — fixed.** Gifts/Spending/Contributions-made
   blocks no longer show "Sum: $0.00 (0 X)"; they say "No X loaded for
   2023-2024" when a committee has none.
6. **Navigation + rename (item 7) — fixed.** Persistent top nav
   (Donors/Candidates/Late filings/Status) added to `root.html.heex`;
   site renamed "CalAccess unofficial" (was "CalAccess donor search").
7. **`FLY_API_TOKEN` GitHub secret (item 8) — checked, not removed.** Still
   present with no workflow left to use it; recommended to the user for
   removal, not removed here (see docs/decisions.md #8).

Part 2 (ballot measures, lobbying, advanced search) is intentionally NOT
started this pass -- the user said fix part 1 first. Item 1/3 is the only
blocker left; everything else above is fixed, explained, or flagged as the
next concrete step.

## 2027-01-01 (session: gallery fixes, gallery v2, Schedule D side by side)

- Done: Step 1 of the three-step prompt (phone tables, 10-row committee
  sections with summary nav, plain error pages, header nav wraps on
  phones). Deployed. Commits 0cee122, c1f7f3b.
- Done: gallery v2 on branch `screenshot-gallery` (never merge: test hook).
  Prod mode, real disconnect, phone overflow check, controls coverage,
  review.json counts. Run 2: 69 states, 69 passed, 0 failed, 0 look
  wrong, 0 couldn't capture.
- Done: Schedule D reported total next to ours (`schedule_d_totals`,
  committee page block `#committee-schedule-d-reported`). Section rebuild
  took 24 s. Gift totals unchanged (1,147,580 / $1,634,253,739.17).
- Parked: the date rule (prompt 17 does not exist on this machine; needs
  the approved rule text and its four checks). Ballot measures, lobbying,
  advanced search: not started in this session.
- Ballot measures, scoped 2027-01-01: `BALLOT_MEASURES_CD` is 109 rows,
  elections 2003-2006 only, zero for this cycle, so it cannot drive the
  page. The cycle's measure links live on the Form 460 cover page instead
  (`CVR_CAMPAIGN_DISCLOSURE_CD` BAL_NAME/BAL_NUM/BAL_JURIS/SUP_OPP_CD) and
  on `CVR2_SO_CD`. Free-text measure names need a normalization rule
  before a measure page can group committees; not built.
- Lobbying and advanced search: not started. Each is a new section with
  its own amendment rule to check (lobbying: `CVR_LOBBY_DISCLOSURE_CD`
  38.7 MB, `LPAY_CD` 33.8 MB; advanced search: new FTS over
  employer/city/amount/date/recipient on 1.1M gifts).

## 2027-01-01, later (prompts/20-finish-cal-access.md)

### Part 1: push. Done. 4 commits scanned (no secrets, no personal details), pushed.

### Part 2: date rule. Done, all four checks passed. Full rebuild 4 m 5 s.
Match rate = (filing, schedule A or C) pairs with a reported Line 1 > 0 and
at least one loaded clean row, our sum vs the reported line, to the cent.

| | pairs | exact | % | dollars off |
|---|---|---|---|---|
| before | 10,401 | 10,364 | 99.64% | $673,347.02 |
| after | 10,387 | 10,382 | 99.95% | $7,329.00 |

1. Match rate: 99.64% -> 99.95% by filings; $673,347.02 -> $7,329.00 off.
2. Regressions: 0 pairs that matched before stopped matching. 15 filings
   (14 pairs) left the cycle entirely: valid periods in 2022, 2025, 2026 or
   2004, each with 1-2 rows dated inside 2023-2024 (largest: filing 3130847,
   a 2025 Form 460 of Kounalakis for Governor 2026, one row of $4,495,438.81
   dated 2024-12-31 -- dropped by the approved rule).
3. Filing 2894784: $5,500.00 -> $7,000.00, matches the reported line. The
   missing $1,500 was a date problem: row dated 2022-02-05 on a filing whose
   period is 2024-01-21 to 2024-02-17. Filing 2707687 (2022 period, amended
   2024): adds nothing; its one 2023-dated row ($1,171.19) is now dropped.
4. Added 27 gifts ($13,015.93), removed 16 ($4,634,628.21). Top 20 of each
   are in the session transcript and reproducible with
   `tmp/calaccess.before-date-rule.sqlite3` vs the new file.

New numbers that must not change: **1,147,591 gifts, $1,629,632,126.89**
(clean subtotal $1,625,966,652.21; 304 flagged gifts, $3,665,474.68).
Row buckets: 1,144,859 loaded by filing period, 2,732 by gift date, 160
flagged "may be a typo"; 13,043,659 rows dropped because their filing's
period is outside the cycle. Rejected rows unchanged at 1,135.

### Part 3: ballot measures. Done. /measures, section rebuild 3 s.
127 links on 86 committees; 20 groups; 91 under "Other measures"; 67
marked hard to decide. No totals per measure. No state per-measure totals
exist in the export, so no match rate. The 20 hard groupings for the user
are the first 20 rows of
`SELECT * FROM ballot_measure_links WHERE hard_to_decide IS NOT NULL
 ORDER BY hard_to_decide, bal_num`, summarised: 4 rows of filer 1268914
with election "1900-01-01"; ~55 with number + place but no election date
(Props 1, 2, 27, 30, 31, 32, 33, 34, 35, 36 and locals); 3 statewide
synonyms ("STATE", "CALIFORNIA", "STATE OF CALIFORNIA") that form their
own groups next to "Statewide" (Props 36, 5, 4).

### Part 4: advanced search. Done. /search. Full rebuild 4 m 49 s.
First build: one four-column trigram table, file 625 MB -> 1,156 MB, fine
locally but live (512 MB machine) "los angeles" timed out cold (>5 s,
DB connection interrupted) and "retired" took 967 ms warm. Three changes,
each timed live (six searches, script live-timing.js):
1. Per-field indexes (employer_fts, filing_name_fts, city index): warm
   all < 200 ms; cold first run still two 20 s timeouts.
2. Warm-up primes ~180 MB of indexes instead of reading the whole 795 MB
   file (which evicted them on the 512 MB machine): cold "retired" 1.9 s,
   employer+recipient 3.2 s.
3. Covering index contributions_id_amount_idx + two-step ranking query:
   cold 111/286/113/564/1626/84 ms; warm 65-313 ms, all six under 1 s.
Result: under 1 s warm for every case; on a machine woken seconds ago the
broadest employer term ("retired", ~100k hits) is 1.6 s once, then fast.
No state totals apply; no match rate.

### Prompt 21 (explore by clicking) — built and live 2027-01-01

Section `priv/sections/60_explore` (build 10 s on a copy of the file; file
795 MB -> 885 MB): donor_groups 309,495; committee_totals 2,308; city_totals
4,826; employer_totals 70,602 (10 placeholders). Rules: docs/rules.md
"Explore lists".

Pages: `/` home lists (biggest donors, top committees, biggest gifts,
measures, browse by, Surprise me); `/donors` (sort amount|name, page,
city=, employer=); `/donors/:id`; `/committees`; `/cities`; `/employers`
(placeholders separate); `/parties` (+ party=); `/candidates` now opens to
office -> district -> person (office=, district=); `/surprise`. Donor, city
and employer names link on donor search, committee pages and advanced
search. Browse tables stack on phones (table-stack CSS), no column hidden.

Live trail (Playwright, 2027-01-01 11:2x UTC, warm machine): home 222 ms ->
see all donors 93 -> Davita Inc. 47 -> DaVita Patient Protection Committee
115 -> another donor 69 -> Sacramento 74 -> a donor from there 604 ms.
Screenshots in the session scratchpad (trail/01..07).

"frank" — two causes found and fixed, both reproduced with a script that
stops the Fly machine and types before the socket connects:
1. Cold machine: the first search ran while the boot warm-up read 180 MB;
   the query waited past the 5 s DBConnection default and failed
   ("interrupted"), page showed the failure message after 6.3 s. Fix:
   search queries get `timeout: 20_000`; a Try again button re-submits.
2. Text typed before the LiveView socket connected never fired
   phx-change; the page sat on the home lists with "frank" in the box for
   15 s (no server log line at all). Fix: `SearchOnConnect` hook in
   assets/js/app.js pushes the box's value once on mount (donor and
   candidate search). After: "Searching…" at +257 ms, results at +4.3 s on
   a cold machine (search 3.7 s); warm 44 ms. Typing "fra"+"nk" 60 ms
   apart: results in 1.5 s, no wrong "No donors found".

Gallery (screenshot-gallery worktree, merged from main): 106 states,
106 passed, 0 failed, 0 look wrong, 0 couldn't capture (local phases);
full run with live phases: see final report. run-gallery.sh now rebuilds
prod assets first and has a "fail" phase for the Try again state.

### Part 5: lobbying. Rule checked and written (docs/rules.md "Lobbying"),
NOT built. Registry tables are 1999-session only; LPAY amendments are full
restatements (confirmed on 29,592 amended filings); the F625P2 vs F635P3B
cross-check is the match rate to run. Not started: the section SQL, pages,
the separate-agent check.


## 2027-01-01, later still (prompts/22-cleanup-and-lobbying.md)

All five parts built, tested (113 tests), deployed and pushed.

1. **Measures.** Section renamed `70_ballot_measures` (runs after explore,
   which it reads). STATEWIDE / STATE / CALIFORNIA / STATE OF CALIFORNIA /
   CA fold to one place. Statewide props group by number within the cycle
   (`P|33`), local measures by number, place and election. Numbers are
   read from BAL_NUM, then from a BAL_NAME like "Proposition 33", then from
   a committee's own name when it states a side ("No on Prop 33 ...").
   Official titles and voter-guide links for Props 1-6 and 32-36 come from
   `priv/sections/70_ballot_measures/official_titles.csv` (copied from
   vigarchive.sos.ca.gov). Prop 33 now lists 6 committees (was 1): 3 from
   cover pages, 3 from committee names. Across the 11 statewide measures:
   59 cover links, 9 cover-name links, 18 committee-name links; 32 links
   name a number not on the 2023-2024 ballot and stay under "as written".
   `/measures/:key` shows Support | Oppose with each committee's itemized
   gifts and top 5 donors. No side total anywhere.
2. **Donors and cities.** `donor_groups` keyed on lower/trim/collapsed
   name, city and employer; `donor_group_members` maps every gift to its
   group. 309,495 -> 286,406 groups (21,894 groups absorb 23,089 raw
   spellings). Gift count and total unchanged: 1,147,591 /
   $1,629,632,126.89. 20 largest combined groups are in the report.
3. **Employers.** Placeholders now also: myself, self*, selfemployed,
   candidate, owner, same, noneretired, n/a ..., not provided, unknown,
   information requested, declined, "-" and ".". 2,259 placeholder rows,
   $1,448,750,302 (mostly blank: $1,340,320,308).
4. **Home.** "Who funds California politics?"; "Biggest ballot measure
   fights" first with both sides; lists load after the socket connects
   (dead render shows the search box and "Loading the lists…"); names over
   90 characters shortened in lists with the full name in the title
   attribute and on the page; plural() fixes "1 committees". Cold timing
   (machine stopped, then one request): HTML in 3.9 s (was 5.6 s on the
   first hit after deploy). The 3.9 s is the machine boot; the lists arrive
   after connect.
5. **Lobbying.** Section `80_lobbying`, pages `/lobbying`,
   `/lobbying/firms[/:id]`, `/lobbying/employers[/:id]`. Rule and the
   independent check are in docs/rules.md. Firms: $633,341,243.35 on 3,083
   filings; employers: $609,343,332.89 on 27,765 filings; 38.2% of
   employer-firm quarters agree to the cent.

Gift match rate on the current file: 10,387 (filing, schedule) pairs on
8,937 distinct filings; 10,382 exact (99.95%); 5 filings miss, $7,329.00
off in total.

Gallery (screenshot-gallery branch 23ac5d8): 135 states: 135 passed, 0 failed, 0 look wrong, 0 couldn't capture. First run found one app bug (long donor names not shortened on the home lists), fixed in 56a3f4e.

## Prompt 23/24 part 1 (2027-01-01): shared layout, hero home, tabbed committee page
Self-hosted Public Sans, `ca-*` CSS variables and shared menu/header/footer (`Layouts.app`),
matching `design/home.html` / `design/committee.html` / `design/home-phone.html`. Home page
rebuilt with the navy hero, 4 quick-action buttons (all real routes), and a live stat strip
(gift count + the 99.95% match rate from prompt 22's filing comparison). Committee page split
into Overview | Money received | Money given | Spending | Late filings | All filings, each its
own route (`/committees/:id[/:view]`); Money received gets the full contributor/type/city,state/
committee ID/employer,occupation/amount/gift date/filed date/transaction # table, with a details
row on narrow screens. Committee ID is always blank -- no reliable field links a contributor to
its own committee filer ID yet. Deferred on purpose: column sorting, the type filter, CSV
download, candidate pages, "How to use this". 113 tests pass; live at
https://cal-access-demo.fly.dev/.

## 2027-01-02 — prompt 25 part A (prompts/25-basics-then-candidates.md)

Done: code that was live committed and pushed first (d5f7872). Committee
table fits without sideways scroll at 1024/1256/1440 (browser check in
cal_access-screenshots/gallery/nav-visibility-check.mjs, failed 4 checks on
the old version, all pass now; type/city/employer join the row from 1200px,
filed date/transaction #/contributor ID from 1540px, otherwise in the
details row). Contributor committee IDs loaded as section
priv/sections/05_contributor_ids (docs/rules.md "Contributor committee IDs",
docs/sections/contributor-ids-checks.md for the 10 hand-check rows). /status
full width, note corrected. /late is a table (date, amount, from, to, PDF);
/candidates, /search, /donors, browse pages and donor pages on the shared
table/input/button classes. Warm-up rewritten to run on its own SQLite
connection, one step at a time, so the Repo pool is never touched (cold-start
timings before/after in the prompt 25 report).
Next: part B, candidate pages, then sorting / type filters / CSV.

### Cold start (prompt 25 A6), measured on the live machine, stopped before every request

`curl` to first HTML byte, 5 runs each. Before: page 8.2–9.2 s, search
8.2–9.3 s, and every first request logged a `DBConnection.ConnectionError`
(a pool connection held > 5 s). Warm-up moved to its own SQLite connection,
one step at a time: no change (8.2–9.2 s / 8.3–9.2 s) — the 5 s was the home
page's own `count(*)` over 1.1M gifts on a cold disk, not the warm-up. Count
read from `meta` instead: page 3.2–4.2 s, search 3.1–4.2 s, zero errors;
in-app time 3–14 ms, the rest is the Fly machine booting (~3 s). Warm-up now
finishes in 11–14 s without touching the pool.
Real browser probe (Playwright, waits for the donor results to render, 5
cold runs): before the warm-up delay, HTML 3.5–18.3 s and results 11.2–26.2 s;
with the warm-up waiting 20 s after boot, HTML 3.4–4.2 s and results
4.2–5.0 s, no errors. Probe: cal_access-screenshots/gallery/cold-search-check.mjs.
