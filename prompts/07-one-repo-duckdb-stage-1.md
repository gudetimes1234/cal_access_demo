# One repo, with DuckDB as stage 1

## User
Me, plus strangers from Reddit who may clone this today.

## Situation
The work is spread across cal_access (Phoenix app and Postgres ingest), cal_access-duckdb-spike (DuckDB classification, possibly a git worktree) and zip-bench (speed tests). I've already shared a link on Reddit.

## Current behavior
I can't tell which copy is the real one. The app still classifies in Postgres, which takes about an hour.

## Desired outcome
One repo. One command goes from zip to a searchable site: DuckDB reads and classifies the raw files, and Postgres gets only the final filings and contributions.

## Phase 1: look, change nothing
1. List every related repo, worktree and branch: path, remote, public or private, last commit, uncommitted work, unpushed commits and size.
2. Say what each one has that the others don't.
3. Recommend which repo to keep and where each piece goes.
4. Tell me which link is public, and whether your plan would break it.

Then stop and wait for my yes.

## Phase 2: combine
1. Commit any loose work where it already lives. Back up every repo with a git bundle, and check that each bundle works.
2. Bring everything into the kept repo on a new branch, keeping commit history where practical. Put benchmarks in bench/ and prompts in prompts/.
3. Run the tests. Show me the final folder tree, then stop and wait for my yes.

## Phase 3: DuckDB becomes stage 1
1. `mix calaccess.ingest` runs DuckDB for reading and classifying, then uses COPY to load only the final rows into Postgres.
2. Keep the run records, checksum, count checks, reject log and active-run switch.
3. Keep the old Postgres path behind a flag until the new one matches it.
4. Report time per step, including the final load with its index. Only suggest changing the index if that step takes over 2 minutes.

## Never
- Never delete a repo, worktree, branch or database. List what's safe to remove, and I'll decide.
- Never push, force-push, rename a repo or change its visibility without my yes.
- Never commit the zip, TSVs, Parquet files, database files, reject logs or secrets.
- Never change a counting rule during the move.
- Never drop the live search index while the site is using it.

## Example
- Input: zip-bench has uncommitted timing results.
- Good: commit them in zip-bench, back it up, then bring them into bench/.
- Bad: copy the scripts over and delete the folder.
- Why: those timings are the evidence behind my Reddit post, and they can't be recovered once they're gone.

## Non-goals
New features, UI changes, other election cycles, deployment, Postgres tuning.

## Evidence
1. The new pipeline on the same zip gives 1,147,580 gifts and $1,634,253,739.17.
2. A row-by-row comparison with the old run shows zero differences. If it doesn't, show me the rows.
3. Total time and time per step, before and after.
4. A fresh clone works using only the README.
