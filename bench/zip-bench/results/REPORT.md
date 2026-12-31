# Zip → searchable donor data: where the time goes

Run 2026-12-30 on this machine. Raw numbers: `timings.tsv`, `searches.tsv`, `rejects.tsv`, `pg_rejects_nul.tsv`.

## Result

**DuckDB: 44 s from zip to searchable, searches 0.01–0.26 s.** Both targets met with margin.
**Postgres: ~132 s after tuning (220 s stock), searches 0.02–0.24 s warm, 1.2 s cold on the worst case.**

One command: `bin/load_duckdb.sh /path/to/dbwebexport.zip` then `bin/search.sh 'ilia'`.

## Machine

| | |
|---|---|
| CPU | 16 cores |
| RAM | 30 GB total, ~11 GB available at start (desktop, Chrome, Claude, Docker use the rest) |
| Disk | NVMe (Samsung MZVLB1T0), btrfs; `/home` 293 GB free. `/tmp` is a 16 GB tmpfs with 3.5 GB free — too small for the 3.9 GB TSV |
| Already running | Docker: temporal + elasticsearch 7.17, postiz, 3 postgres containers (`cal_access-db-1` on :5432), Chrome, node on :4000. Load avg 0.4–0.7 before; peaked 7.4 during the runs |
| Zip | cached locally, 1,613,280,206 B, SHA-256 `d87ea426…541d` — no download |
| Cache state | after step 1 the TSV is in page cache, so every later step is a warm read |

## Rows (never skipped silently)

| | rows |
|---|---|
| Lines in RCPT_CD.TSV | 20,604,607 (1 header) |
| Rows read | **20,604,606** |
| Loaded (DuckDB) | 20,604,592 |
| Rejected at parse | 14 — all `MISSING COLUMNS`: 7 records each split across 2 physical lines by a line break inside `CTRIB_NAML` (lines 6754635/36, 7611444/45, 7867343/44, 7877977/78, 8043795/96, 8047072/73, 8862570/71). Logged with line, column, reason; raw text never stored |
| Date / amount cast failures | 0 / 0 (date format is `M/D/YYYY h:mm:ss AM`) |
| Postgres loaded | 20,604,432 = DuckDB rows − **160 rows holding a NUL byte** in a kept column. Postgres `text` cannot store 0x00; these are written to `pg_rejects_nul.tsv` (filing_id, amend_id, reason), not dropped |
| Check | 20,604,592 + 14 = 20,604,606 ✓; 20,604,432 + 160 = 20,604,592 ✓ |

## 1. Step table (final recipe). Floor = step 2 = 1.6 s

| step | engine | seconds | rows/s | × floor |
|---|---|---|---|---|
| 1 unzip RCPT_CD.TSV only (3.9 GB) | common | 19.5 | 199 MB/s | 12× |
| 2 read + `wc -l` (floor) | common | **1.6** | 12.7 M | 1× |
| 2 read only (`cat >/dev/null`) | common | 1.4 | — | 0.9× |
| 3a escape bare CR (`sed`) | common | 18.0 | 1.14 M | 11× |
| 1+3a fused `unzip -p … \| sed` (replaces 1 and 3a) | common | **22.9** | 0.90 M | 14× |
| 3b parse → 12-col Parquet (16 threads) | duckdb | **12.9** | 1.60 M | 8× |
| 4 Parquet → table, typed | duckdb | **8.6** | 2.39 M | 5× |
| 5 index | duckdb | **0** (none; see below) | — | — |
| 6 search count / page (median) | duckdb | **0.24 / 0.01–0.26** | — | — |
| **DuckDB end to end from zip (`load_duckdb.sh`)** | duckdb | **44.0** | 0.47 M | 27× |
| 4a export same rows to TSV for PG (incl. NUL split) | pg | 7.0 | 2.96 M | 4× |
| 4b COPY (final: UNLOGGED, 8 parallel chunks) | pg | **13.1** | 1.57 M | 8× |
| 5 `pg_trgm` GIN index (final: 4 GB mwm, 8 workers) | pg | **41.0** | 0.50 M | 26× |
| 6 search count / page (median, warm) | pg | **0.02–0.23 / 0.02–0.04** | — | — |
| **Postgres end to end** (44 shared‑prefix 22.9+12.9 … + 7.0 + 13.1 + 41.0) | pg | **≈ 97 s on top of the 35.8 s parse** ≈ **132 s** | | |

The unzip is the slowest *required* step for DuckDB: `inflate` is single-threaded and CPU-bound (`bsdtar` gave the same 18.5 s). Everything after it runs at 5–8× the read floor.

## 2. Slowest step, before → after each change (one change per row)

| step | change | before | after |
|---|---|---|---|
| 3 DuckDB parse | **baseline `read_csv` with `new_line='\r\n'`, `store_rejects`: hit the 600 s cap** (16 cores at 100 %, 7.3 GB RSS, still inside the CSV read). Cause, proven on a 1 M‑line sample: the file has 9,368 lines with a bare `\r` inside a field; DuckDB 2.0.1's strict parser cannot sniff it (`new_line='\n'` → "could not detect dialect"), with `new_line='\r\n'`+`store_rejects` it returns **0 rows and 0 rejects**, and with `strict_mode=false` it returns the right count but **76 of the sample rows come back with a non-numeric FILING_ID** (silently corrupted). Fix: `sed 's/\r$//; s/\r/\\r/g'` pre-pass, then `new_line='\n'` strict | >600 | 18.0 + 12.9 = 30.9 |
| 1+3a | fuse unzip and sed into one stream (no 3.9 GB intermediate) | 19.5 + 18.0 = 37.5 | 22.9 |
| 1 | `bsdtar` instead of `unzip` | 19.5 | 18.5 (not adopted; same cost, inflate-bound) |
| 1+3 | pipe the stream straight into DuckDB `/dev/stdin` | 22.9 + 12.9 = 35.8 | 61.9 (rejected: DuckDB reads a pipe single-threaded) |
| 5 PG GIN | `maintenance_work_mem` 64 MB → 4 GB | 87.7 | 67.8 |
| 5 PG GIN | allow 8 parallel maintenance workers (PG18 parallel GIN build; also raised `max_parallel_workers`/`max_worker_processes` so 8 could start) | 67.8 | 48.4 (41.0 on the final UNLOGGED table) |
| 4b PG COPY | `UNLOGGED` table | 49.0 | 34.5 |
| 4b PG COPY | split file into 8 line-chunks, 8 concurrent `COPY`s (split time included) | 34.5 | 13.1 |
| 4a PG export | first export used `text` format: PG would have reinterpreted backslashes in 203 rows (`\t` → tab, shifting columns). Switched to quoted CSV. Then PG rejected the load at line 8,558,963 (NUL byte) → split NUL rows out, counted | 3.6 (wrong) | 7.0 (correct) |

## 3. DuckDB vs Postgres (same 12 columns; PG has 160 fewer rows, the NUL ones)

| | DuckDB 2.0.1 | Postgres 18.7 (Docker) |
|---|---|---|
| Load after parse (steps 4–5) | 8.6 s | 7.0 + 13.1 + 41.0 = 61.1 s (stock settings: 7.0 + 49.0 + 87.7 = 143.7 s) |
| End to end from zip | **44 s** | **≈132 s** (≈220 s stock) |
| Search `ilia` (86,807 hits) count / page | 0.24 / 0.015 s | 0.15 / 0.016 s |
| Search `spielberg` (354 hits) | 0.24 / 0.26 s | 0.02 / 0.02 s |
| Search `smith` (113,479 hits) | 0.25 / 0.01 s | 0.23 / 0.04 s warm; **1.23 s first run** |
| Hit counts | identical on all three | identical on all three |
| Size on disk | **877 MB** (table, no index) | 3,137 MB (2,504 MB heap + 632 MB GIN); 4.1 GB data dir |
| Index | none: DuckDB has no substring index (its FTS extension is word-level). A 16-thread `ILIKE` scan of 20.6 M names takes 0.24 s, so none is needed on this machine | `pg_trgm` GIN, 41 s to build |
| Search shape | flat ~0.25 s regardless of selectivity (full scan) | 0.02 s for rare terms, grows with hit count; first touch pays for index pages |

DuckDB search spends ~3 CPU-seconds per query across 16 threads; on a 2–4 core box that same scan would be ~1 s, and Postgres's index would win on rare terms. Here, DuckDB wins on load time by 3×, disk by 3.6×, and ties on search.

## 4. What most likely made the old pipeline slow

From reading `cal_access/lib/cal_access/ingest/*.ex` and the migrations (read-only): the old `mix calaccess.ingest` streams RCPT_CD.TSV **line by line through a single Elixir process** (`Stage.copy_file`: `File.stream!(:line)` → `Parser.parse_line` per line → `COPY stg_rcpt FROM STDIN` with all **63 columns plus `ingest_run_id` and `line_number`**), then runs `Classify.statement_a!` which casts dates and amounts with SQL functions (regex per row) and joins over that wide 20.6 M-row staging table, and finally inserts into `contributions`, a table that **already carries two `pg_trgm` GIN indexes and a btree** (`create_search_index` migration runs before any load), so every inserted row updates three indexes. Measured here: Postgres COPY of a 12-column CSV already prepared on disk is 49 s single-threaded; a 65-column text COPY fed at the pace of one BEAM process parsing 20.6 M lines is the step I'd expect to dominate, with the wide-row classification scan second and the index-maintained inserts third. I did not time the old pipeline itself (its database was off limits), so this is an inference from code shape plus these measurements — **confidence: moderate (~70 %) that staging COPY + Elixir parsing is the largest share; high (~90 %) that the hour is split across those three stages rather than caused by one bug.** The spike doc's own 2-thread DuckDB run (89 s parse, 120 s classify) is consistent with that split. To confirm, wrap each `Repo.query!` in `classify.ex`/`stage.ex`/`load.ex` with a timer and run once; that's a 20-line change.

## Files

- `bin/load_duckdb.sh ZIP` — the one command (prints rows read/loaded/rejected, seconds per step, exits 2 on a count mismatch)
- `bin/search.sh 'fragment'` — DuckDB search; `bin/search_pg.sh` — Postgres search
- `bin/pg_start.sh [-c k=v …]` — throwaway `zipbench-pg` container; `bin/pg_copy_parallel.sh`; `sql/*.sql`
- `data/rcpt.duckdb` — the datastore (877 MB). Postgres data in `pg/` (4.1 GB, root-owned by the container).

Cleanup when done: `docker rm -f zipbench-pg` and delete `zip-bench/pg` and `zip-bench/data/{extract,fixed.tsv,narrow.tsv,parts}` (~12 GB). Not done automatically.
