# DuckDB ingest spike, in a separate worktree

## User
Me, waiting on a slow Postgres ingest that may finish after this does.

## Situation
Another session is running `mix calaccess.ingest` in the main worktree. It stages 20.6M RCPT_CD rows in Postgres and classifies them there. The zip is already downloaded and cached.

## Current behavior
Classification takes most of an hour because Postgres scans wide rows for a job that needs a few columns.

## Desired outcome
DuckDB reads the two TSVs, applies the same counting rules, and writes only the final filings and contributions to a separate Postgres database. I get row counts, total amount and time per step.

## Constraints
- Create a new git worktree and branch. Commit there only.
- First, read the approved plan and the current ingest code, including uncommitted changes in the main worktree. List the counting rules and the file each came from.
- Check that only ONE Postgres ingest is running. If there are two, tell me and wait.
- Reuse the cached zip, read-only. Record its SHA-256. Extract into this worktree's own temp folder.
- Check free disk space before extracting, and report it.
- Use a new database name for this worktree.
- Start with the DuckDB CLI and a SQL file, called from a mix task. Check current DuckDB docs first.
- Cap DuckDB's threads and memory so the other job keeps moving.
- Read only the needed columns, all as text. Treat quotes as literal. Convert types with safe casts, and count the failures.
- Convert each TSV to Parquet once, so rule changes don't mean re-reading the text.

## Rules that must not change
1. Pick each filing's highest AMEND_ID with receipt rows, using ALL its rows, before filtering by date, form type or memo code.
2. Count form types A and C. Exclude I and F401A in their own bucket.
3. MEMO_CODE X is superseded. MEMO_CODE 0 counts normally.
4. Form 496 (F496P3) rows, by whether a same-filer Form 460 period covers the date:
   - Covered, matches an A/C row: superseded.
   - Covered, no match: show with a label, outside the subtotal.
   - Not covered, matches an A/C row: flag "possible duplicate", outside the subtotal.
   - Not covered, no match: count normally.
5. Unique key: run, filing_id, amend_id, form_type, line_item. A collision stops the run.
6. Every row read lands in exactly one bucket, balanced per file.

If the existing code disagrees with these rules, stop and show me the difference.

## Never
- Never stop, restart or change the other ingest, its database, its containers or its files.
- Never let DuckDB silently skip bad lines. Log file, line number, column and reason.
- Never store or print raw rejected lines. They can contain phone numbers and addresses.
- Never adjust a rule to make the numbers match.
- Never merge this branch or delete the Postgres version.

## Examples
**Mismatch**
- Input: DuckDB loads 40 more gifts than Postgres.
- Good: list those 40 rows and the rule that treats them differently.
- Bad: tweak the query until the counts agree.
- Why: either version could be wrong, and the difference shows us which.

**Bad line**
- Input: a row has 56 columns instead of 63.
- Good: reject it, and log the line number and reason.
- Bad: pad the missing columns with nulls and load it.
- Why: its fields are shifted, so the "donor" and "amount" would be fiction.

## Non-goals
UI changes, incremental loading, other election cycles, deployment, replacing the main ingest.

## Evidence
1. Rows read, compared with the earlier scan: about 20,604,607 for RCPT_CD and 727,758 for CVR. Explain any gap, such as a header line.
2. In-cycle rows BEFORE amendments are resolved: 1,635,192 in the earlier scan.
3. Every bucket, balanced per file.
4. Rows loaded and total amount from two DuckDB runs. They must match.
5. Time per step.
6. Once the Postgres run finishes: a row-by-row comparison, not just totals.

Start now. Stop only for the cases above, or if you're low on disk space.
