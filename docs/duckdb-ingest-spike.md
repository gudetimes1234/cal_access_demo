# DuckDB ingest spike

Branch `duckdb-ingest-spike`, built in a separate git worktree while the
main Postgres-staging ingest (`mix calaccess.ingest`) ran in the main
worktree. Does NOT replace or modify the main ingest
(`lib/cal_access/ingest/*`); this is a side-by-side comparison only.

## The problem

California campaign-finance filings (CalAccess) ship as a ~1.6GB zip of
pipe-free, tab-separated `.TSV` files. The two files this spike touches:

* `RCPT_CD.TSV` -- ~20.6M rows, one per campaign-contribution ("gift")
  line item on a filing.
* `CVR_CAMPAIGN_DISCLOSURE_CD.TSV` -- ~727K rows, one cover-page row per
  filing (filer, dates, form type).

A naive `COPY` of every row is wrong: the same filing can be amended
multiple times (only the latest amendment should count), the same
transaction can be reported on more than one form, and some rows are
explicitly not real contributions (late/411 reports, memo-only entries
superseded by a later non-memo row). The question this spike answers is
**not** "is DuckDB faster than Postgres at loading rows" -- it's "can a
DuckDB-based pipeline apply the exact same counting rules as the
Postgres pipeline and land on the exact same numbers, faster to iterate
on because there's no staging-table round trip."

## Counting rules (same source of truth as the main ingest)

Every rule here is taken from the main ingest's own code, not re-derived:

| Rule | Source |
|---|---|
| Amendment winner = MAX(amend_id) over ALL staged rows of a filing, before any filter | `lib/cal_access/ingest/classify.ex` `statement_a!/3`, the `winner` CTE |
| FORM_TYPE A/C counted; I/F401A excluded | `classify.ex` `statement_a!/3`; `lib/cal_access/ingest/rules.ex` `rcpt_buckets/0` |
| MEMO_CODE X superseded; '0' counts normally | `classify.ex` `statement_a!/3` |
| F496P3 four-way covered/matched decision | `rules.ex` `classify_496/2`; `classify.ex` `statement_b1/1` |
| Unique key (run, filing_id, amend_id, form_type, line_item) | plan Decision 1; enforced by Postgres's own unique index here |
| Balanced-bucket invariant per file | plan Decision 15; `rules.ex` `rcpt_buckets/0`/`cvr_buckets/0` |

A row not matching any of the seven named RCPT buckets (`loaded`,
`out_of_cycle`, `superseded_amendment`, `superseded_memo_x`,
`superseded_496_dup`, `excluded_form_type`, `rejected`) is left with a
`NULL` bucket -- mirroring a real gap in `classify.ex`'s `CASE` (no final
`ELSE`), not a loosened rule. If that ever happens on real data, the
per-file invariant check (which sums only the named buckets) will not
balance and the run halts, in both pipelines. Zero rows hit it in the
2023-2024 cycle.

SQL lives in `priv/duckdb_ingest/`:

* `00_schema.sql` -- the new database's `ingest_runs`/`filings`/
  `contributions`/`rejected_rows` tables (same shape as the main ingest's
  final tables, no staging tables -- DuckDB does that part).
* `01_csv_to_parquet.sql` -- TSV -> Parquet, VARCHAR-only, structural and
  NUL-byte rejects logged (never the raw line).
* `02_classify_and_load.sql` -- amendment resolution, counting rules,
  F496P3 four-way check, load into the new Postgres DB.

## How to run it, from nothing

Prerequisites: Elixir/Erlang (see the main repo's `mix.exs`), the
`duckdb` CLI on `PATH`, `unzip` and `perl`, and a Postgres server
reachable at `localhost:5432` with user/password `postgres` (the same
server `docker-compose.yml` in the main worktree brings up for
`cal_access_dev` -- this spike creates its own separate database on it,
never touching `cal_access_dev`).

```
git clone <this repo>
cd cal_access-duckdb-spike   # or whatever you named the worktree
mix deps.get
mix compile

# Postgres must be reachable; from the main cal_access checkout:
#   docker compose up -d

mix calaccess.duckdb_ingest --zip /path/to/dbwebexport.zip --run-label my_run
```

The task verifies the zip's SHA-256 against a hardcoded expected value
before doing anything else, and refuses to run if it doesn't match.
Options (see `lib/mix/tasks/calaccess.duckdb_ingest.ex` for the full
list): `--cycle` (default `2023-2024`), `--pg-dbname` (default
`cal_access_duckdb_spike`, never `cal_access_dev`), `--work-dir`
(default `tmp/duckdb-spike`, inside the worktree, never `/tmp`),
`--skip-convert` (reuse Parquet already staged, skip extract/fix/convert
for a second run against the same data), `--memory-limit` (default
`2GB`), `--threads` (default `2`).

To inspect results afterward:

```
PGPASSWORD=postgres psql -h localhost -U postgres -d cal_access_duckdb_spike \
  -c "SELECT * FROM ingest_runs WHERE run_label = 'my_run'"
```

## Results

### Environment (measured 2026-12-30/31)

* CPU: Intel Core i9-9880H, 8 cores / 16 threads, 2.30GHz base.
* RAM: 30.9 GiB total. Note: at measurement time the machine had other
  active workloads (a concurrent Postgres run on `cal_access_dev`, a
  Temporal stack, other containers) and ~18GiB of swap in use -- these
  timings are **not** an idle-machine baseline.
* Disk: NVMe SSD (`nvme0n1`, Samsung MZVLB1T0HBLR), not rotational. The
  spike's work directory (`tmp/duckdb-spike/`) lives on this disk
  (btrfs).
* Source zip: the 1.6GB `dbwebexport.zip` was read from a `tmpfs`
  (RAM-backed) mount, not the NVMe disk, in every run below -- so the
  "already cached" question doesn't quite apply: it was never on disk to
  begin with, and every extraction below is a memory-speed read, not a
  disk I/O measurement.
* DuckDB: v2.0.1 (Cyanoptera).
* PostgreSQL: server 17.12 (Debian 17.12-1.pgdg13+1), `psql` client 18.7.

### DuckDB pipeline: 3 full runs, from a clean work directory each time

Each run deleted `tmp/duckdb-spike/` first, so each repeats the full
extract -> fix -> convert -> classify -> load sequence (no
`--skip-convert`).

| Step | Run 1 | Run 2 | Run 3 | Median |
|---|---|---|---|---|
| Extract (unzip) | 22s | 19s | 20s | 20s |
| Fix embedded CR (perl) | 19s | 19s | 18s | 19s |
| TSV -> Parquet (DuckDB) | 90s | 87s | 88s | 88s |
| Classify + load (DuckDB -> Postgres) | 121s | 115s | 114s | 115s |
| **Total (`time mix calaccess.duckdb_ingest`)** | **4m27.167s** | **4m8.899s** | **4m8.687s** | **4m8.899s** |

All three runs loaded the identical result: **1,147,580 contribution
rows, SUM(amount) = $1,634,253,739.17**, plus 9,360 cover-page rows. Full
per-bucket breakdown (identical in all three runs):

* RCPT (20,604,430 parsed rows): loaded 1,147,580; out_of_cycle
  13,312,019; superseded_amendment 6,095,666; superseded_memo_x 8,358;
  superseded_496_dup 21,625; excluded_form_type 18,059; rejected 1,123.
* CVR (727,755 parsed rows): loaded 9,360; not_needed 679,745;
  superseded 38,650.
* Parquet-conversion rejects (structural + NUL-byte, not counted above):
  RCPT 176, CVR 2.

**Cross-check, not a speed claim:** the main Postgres pipeline's own
active run in `cal_access_dev` (`ingest_runs.id = 6`) also loaded exactly
1,147,580 contribution rows summing to $1,634,253,739.17. Two independent
implementations of the same counting rules landed on the same numbers.
That is the whole point of this spike. It is not evidence the numbers
match the real CalAccess filings -- that was never checked here.

### Postgres pipeline: real time and settings, from the logs

The main ingest has no separate log file; its timing lives in
`cal_access_dev.ingest_runs`. Two completed runs are recorded there
against the same zip:

| run id | started | finished | elapsed | status |
|---|---|---|---|---|
| 4 | 2026-12-30 03:54:00 | 2026-12-30 05:15:07 | 1h 21m 7s | complete |
| 5 | 2026-12-30 04:37:05 | -- | -- | `running`, never finished (abandoned/superseded; `is_active=false`) |
| 6 (active) | 2026-12-30 04:47:21 | 2026-12-30 07:43:59 | 2h 56m 38s | complete |

Run 4 and run 6 overlap in time with run 5 and with each other, and both
overlap with this spike's own DuckDB runs -- these are not clean,
isolated measurements, which is almost certainly why run 6 took more
than twice as long as run 4 on the same data. Treat "1h 21m" and "2h 57m"
as two real, unfiltered observations on a shared, busy machine, not as
"the" Postgres time.

**Postgres was not tuned.** The server is the stock `postgres:17` Docker
image from `docker-compose.yml`, with no custom `postgresql.conf` and no
container CPU/memory limits. Settings confirmed directly from
`pg_settings`, all at the image's defaults:

* `shared_buffers` = 128MB
* `work_mem` = 4MB
* `maintenance_work_mem` = 64MB
* `effective_cache_size` = 4GB
* `max_wal_size` = 1GB
* `max_connections` = 100
* `synchronous_commit` = on, `fsync` = on, `full_page_writes` = on

Not measured: how long the Postgres run's COPY-into-staging-tables step
takes versus its classification/load step, since that pipeline doesn't
split timing by step the way this spike's mix task does.

### Substring name search, DuckDB alone

The final `contributions` table that `02_classify_and_load.sql` inserts
(the loaded "gifts") lives only in Postgres and as a `TEMP TABLE` inside
DuckDB that disappears when the DuckDB process exits -- it is not left
behind in the persisted `.duckdb` file. To test DuckDB's own search speed
on exactly that data, a one-off session pulled the 1,147,580 loaded rows
for run 3 out of Postgres into a native (non-temp) DuckDB table via
DuckDB's Postgres scanner, then ran every search against that local
DuckDB table only -- no Postgres round-trip during the timed searches:

| Search (`ctrib_naml ILIKE '%...%'`) | Matches | Time |
|---|---|---|
| `%smith%` | 5,430 | 0.009s |
| `%newsom%` | 61 | 0.007s |
| `%union%` | 12,386 | 0.006s |

No index; a full unordered-column scan over 1.1M rows each time.

## Known gaps vs. the main pipeline

* Classification-time rejects (bad `RCPT_DATE`/`AMOUNT`, and the
  NUL-byte case below) are logged with `line_number = NULL` here, since
  DuckDB's CSV reader doesn't expose a line number for a row that parsed
  structurally. Structural rejects (wrong field count) DO have a real
  line number, via DuckDB's `store_rejects`.
* `rcpt_memo_x_count` is not populated in this spike's `ingest_runs`
  (stays 0); the underlying `superseded_memo_x` bucket count is still
  correct and visible in the per-run bucket breakdown.
* No row-by-row comparison of the actual `filings`/`contributions`
  content (filer names, dates, amounts per row) against the main
  Postgres ingest's own tables -- only the per-bucket counts and the
  amount sum were cross-checked.
* The TSV -> Parquet and classify steps ran with DuckDB capped at
  `memory_limit='2GB'`/`threads=2` on purpose, to share the machine with
  a concurrent Postgres ingest. Those caps, not just the machine's other
  load, likely understate what DuckDB could do alone on this hardware.
* Substring search above is a single ad-hoc query against one
  materialized copy of one run's data, not a benchmark suite -- no
  index, no repeated-run variance measurement, no comparison against
  Postgres `ILIKE`/`pg_trgm` on the same column.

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
which does track a real line number for this -- see above).
