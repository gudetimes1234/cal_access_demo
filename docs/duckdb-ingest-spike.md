# DuckDB ingest spike

Branch `duckdb-ingest-spike`, built in a separate git worktree while the
main Postgres-staging ingest (`mix calaccess.ingest`) ran in the main
worktree. Does NOT replace or modify the main ingest
(`lib/cal_access/ingest/*`); this is a side-by-side comparison only.

## What it does

```
zip (cached, read-only) -> extract 2 TSVs -> escape embedded CR ->
DuckDB: TSV -> Parquet (once) -> DuckDB: classify -> a NEW Postgres DB
```

```
mix calaccess.duckdb_ingest --zip /path/to/dbwebexport.zip --run-label my_run
mix calaccess.duckdb_ingest --zip /path/to/dbwebexport.zip --run-label my_run_2 --skip-convert
```

See `lib/mix/tasks/calaccess.duckdb_ingest.ex` for all options.
SQL lives in `priv/duckdb_ingest/`:

* `00_schema.sql` -- the new database's `ingest_runs`/`filings`/
  `contributions`/`rejected_rows` tables (same shape as the main ingest's
  final tables, no staging tables -- DuckDB does that part).
* `01_csv_to_parquet.sql` -- TSV -> Parquet, VARCHAR-only, structural and
  NUL-byte rejects logged (never the raw line).
* `02_classify_and_load.sql` -- amendment resolution, counting rules,
  F496P3 four-way check, load into the new Postgres DB.

## Counting-rule-to-file map

Every rule implemented here is taken from the main ingest's own code,
not re-derived:

| Rule | Source |
|---|---|
| Amendment winner = MAX(amend_id) over ALL staged rows of a filing, before any filter | `lib/cal_access/ingest/classify.ex` `statement_a!/3`, the `winner` CTE |
| FORM_TYPE A/C counted; I/F401A excluded | `classify.ex` `statement_a!/3`; `lib/cal_access/ingest/rules.ex` `rcpt_buckets/0` |
| MEMO_CODE X superseded; '0' counts normally | `classify.ex` `statement_a!/3` |
| F496P3 four-way covered/matched decision | `rules.ex` `classify_496/2`; `classify.ex` `statement_b1/1` |
| Unique key (run, filing_id, amend_id, form_type, line_item) | plan Decision 1; enforced by Postgres's own unique index here |
| Balanced-bucket invariant per file | plan Decision 15; `rules.ex` `rcpt_buckets/0`/`cvr_buckets/0` |

## A documented, deliberate gap (not a loosened rule)

The real `classify.ex` `statement_a!/3` CASE has no final `ELSE` and
leaves `bucket` `NULL` for a row whose `MEMO_CODE` is some non-blank,
non-`'X'`, non-`'0'` value, or whose `FORM_TYPE` is outside
`{A,C,F496P3,I,F401A}`. This SQL reproduces that exact behavior (also
leaving `bucket` `NULL`) rather than inventing a reject bucket that
doesn't exist in `rules.ex`. Zero real 2023-2024 rows hit either case
(confirmed in both this run and the plan's earlier full-file scan), so
it never fires in practice; if it ever does, the invariant check (which
sums only the named buckets) will not balance and will halt, exactly as
it would in the Postgres pipeline.

## A new finding this spike surfaced

Both `RCPT_CD.TSV` (9,367 occurrences) and `CVR_CAMPAIGN_DISCLOSURE_CD.TSV`
(1 occurrence) contain a literal lone CR (0x0D) inside a field -- not part
of the file's `\r\n` line terminator. DuckDB's CSV reader can misparse a
bare CR as a row break even with `quote=''`/`escape=''`. The mix task
escapes these to the literal two characters `\r` before handing the file
to DuckDB, mirroring exactly what the main ingest's
`lib/cal_access/ingest/parser.ex` `copy_field/1` already does for the
Postgres `COPY` payload -- so both pipelines see the same logical rows.
This was not previously called out in the approved plan's Verified
section and is worth folding into the main ingest's own test fixtures.

Also: 162 RCPT rows and 2 CVR rows contain a NUL byte (0x00) in a column
this pipeline keeps -- valid UTF-8, but something Postgres's `text`
columns can never store (same reasoning as `parser.ex`'s own NUL-byte
check). These are filtered out at the Parquet-conversion step and logged
as a reject without a line number (a known gap vs. the main pipeline,
which does track a real line number for this -- see below).

## Known gaps vs. the main pipeline

* Classification-time rejects (bad `RCPT_DATE`/`AMOUNT`, and the NUL-byte
  case above) are logged with `line_number = NULL` here, since DuckDB's
  CSV reader doesn't expose a line number for a row that parsed
  structurally. Structural rejects (wrong field count) DO have a real
  line number, via DuckDB's `store_rejects`.
* `rcpt_memo_x_count` is not populated in this spike's `ingest_runs`
  (stays 0); the underlying `superseded_memo_x` bucket count is still
  correct and visible in the per-run bucket breakdown.

## Results (2026-12-30 run against the verified zip)

* Zip SHA-256: `d87ea426b80fac09d0c85b8f0d4cfc93bbe74deb36b4b4afa43cf4deaaef541d`
  (matches the value the orchestrator verified before this spike started).
* Disk: 302G free on this worktree's filesystem before extracting (`df -h`).
* Rows read (physical lines minus header): RCPT_CD 20,604,606, CVR
  727,757 -- both match `wc -l` on the extracted files minus one header
  line, and match the earlier scan's totals exactly.
* Structural + NUL-byte rejects at Parquet conversion: RCPT_CD 176
  (14 field-count -- the real 7 line-break-inside-`CTRIB_NAML` pairs from
  the plan's Verified section -- + 162 NUL-byte), CVR 2 (0 field-count +
  2 NUL-byte).
* Per-file bucket breakdown (both runs, identical):
  * RCPT: loaded 1,147,580; out_of_cycle 13,312,019; superseded_amendment
    6,095,666; superseded_memo_x 8,358; superseded_496_dup 21,625;
    excluded_form_type 18,059; rejected 1,123. Sum = 20,604,430 = rows
    read minus the 176 Parquet-stage rejects. Balances.
  * CVR: loaded 9,360; not_needed 679,745; superseded 38,650. Sum =
    727,755 = rows read minus the 2 Parquet-stage rejects. Balances.
* In-cycle rows BEFORE amendment resolution: not separately measured in
  this spike (the plan's earlier 1,635,192 figure is from a read-only
  scan without amendment resolution applied). This spike's 1,147,580
  `loaded` figure is AFTER amendment resolution, F496P3 dedup, and
  memo/form-type exclusion, so it is expected to be lower, not a
  discrepancy.
* Two DuckDB runs (`duckdb_spike_run_1`, `duckdb_spike_run_2`), same
  Parquet files, same classification SQL: **MATCH** -- 1,147,580 rows
  loaded, `SUM(amount) = 1,634,253,739.17`, both times.
* Timing: extract ~25s, CR-escaping preprocess ~21s, TSV->Parquet ~89s,
  classify+load ~120s per run (DuckDB capped at `memory_limit='2GB'`,
  `threads=2`, conservative so the concurrent Postgres ingest kept
  making progress).

## Still pending

A row-by-row comparison against the main Postgres ingest's `filings`/
`contributions` is deferred until that run finishes -- per the brief,
this spike does not wait on it or touch its database.
