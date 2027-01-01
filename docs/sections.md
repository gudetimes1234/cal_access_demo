# How a section is built (the builder contract)

One section = one directory under `priv/sections/NN_name/` plus its Elixir
code, tests and docs. The build task discovers sections by directory; nothing
is registered anywhere else. Sections only ever read the Parquet lake and the
tables that already exist in the SQLite file; they never read the zip.

## Files a section owns

| File | Purpose |
|---|---|
| `priv/sections/NN_name/schema.sql` | `DROP TABLE IF EXISTS` + `CREATE TABLE` for every table the section owns. Must be re-runnable. Table names are prefixed with the section's noun (`candidate_links`, `expenditures`, `late_contributions`) and never collide with another section's. **No address, phone or email columns. Ever.** |
| `priv/sections/NN_name/load.sql` | DuckDB. Reads `read_parquet(getvariable('parquet_dir') \|\| '/<table>.parquet')`, writes `INSERT INTO sq.<table>`. Variables available: `parquet_dir`, `sqlite_path`, `from_date`, `to_date` (the cycle), `run_label`, `source_cycle`. Macros: `calaccess_parse_date(s)`, `calaccess_parse_amount(s)`. Money is stored as **integer cents**, dates as ISO `YYYY-MM-DD` text, booleans as 0/1. Use `error('...')` to halt on an invariant failure rather than loading doubtful rows. |
| `priv/sections/NN_name/post.sql` | sqlite3. Indexes (and any FTS5 table) built once after the load. |
| `priv/sections/NN_name/fixture.sql` | sqlite3. Real rows for the test suite (copy them from the built file with `.mode insert`). |
| `lib/cal_access/<name>.ex` | Context module: plain `Repo.query!` with `?` params, returns maps. Paging through `CalAccess.Paging.page/3`. Money out as `Decimal` via `CalAccess.Search.cents_to_decimal/1`. |
| `lib/cal_access_web/live/<name>_live.ex` | Page(s). Wrap in `<Layouts.app flash={@flash}>`. Format money with `money/1` (already imported). Every page that shows a number the section computed carries the label **"not yet checked against official filings"**. |
| `lib/cal_access_web/router.ex` | Add routes inside the section's own comment block (`# -- name --`) to keep merges clean. |
| `test/cal_access/<name>_test.exs`, `test/cal_access_web/live/<name>_live_test.exs` | Tests against the fixture rows. |
| `docs/rules.md` | Append the section's counting rule: which table, how amendments behave **in that table** (checked on a real original/amendment pair, with the filing ids), which rows count and which don't, what the state's own summary figure is and how you compared against it across every filing, with the match rate and the biggest mismatches. |
| `docs/sections/<name>-checks.md` | The checker packet: the rule in words, the raw tables, your numbers (row counts, totals, match rate), and **3 numbers for a human to check** -- each with a PDF link (`https://cal-access.sos.ca.gov/PDFGen/pdfgen.prg?filingid=F&amendid=A`), the page, and the exact number printed there. |

## Filer ids: resolve through `filer_xrefs` first

A `FILER_ID` in CVR_*/EXPN_CD/S49x_CD/etc. is sometimes a legacy XREF id. The
shared `filers` table is keyed by the canonical id; `filer_xrefs(xref_id,
filer_id)` maps the legacy one (1:1). In SQL:

```sql
coalesce((SELECT x.filer_id FROM filer_xrefs x WHERE x.xref_id = t.filer_id), t.filer_id)
```

In Elixir: `CalAccess.FilerRegistry.resolve/1` and `.name/1`. 99.2% of the
committees in our filings resolve; the rest fall back to the cover-page name.

## Building while you work

```sh
mix calaccess.build_section <name> \
  --base /home/gudetimes/github/cal-access-mix/cal_access/priv/data/calaccess.sqlite3 \
  --lake-dir /home/gudetimes/github/cal-access-mix/cal_access/tmp/parquet-lake
CALACCESS_DB=tmp/sections/<name>.sqlite3 PORT=40xx mix phx.server
```

That copies the current full file and rebuilds only your tables (seconds to a
couple of minutes). **One build runs at a time on this machine**: the task
holds a lock and refuses to start while another is running -- wait and retry,
never work around it. You never run the full `calaccess.build_sqlite`; the
lead does that once at merge time.

Raw data: Parquet lake at
`/home/gudetimes/github/cal-access-mix/cal_access/tmp/parquet-lake/<sha>/`,
one file per table, lowercase. Codebook and form PDFs as text:
`/home/gudetimes/github/cal-access-mix/reference/*.txt` (`CalAccessTablesWeb.txt`
is the table/column reference; `460.txt`, `496_(6-01).txt` etc. are the forms).
Query with `duckdb -no-agent -c "..."`.

## Never
- Reuse the gift rules (`02_classify.sql`) on another table without checking
  how *that* table's amendments behave.
- Touch `02_classify.sql`, `03_load_sqlite.sql`, `priv/sqlite/schema.sql`,
  `priv/sqlite/post.sql`, the `contributions`/`filings`/`filing_totals`
  tables, `lib/cal_access/parity.ex`, or the header/footer layout.
- Show a zero when the truth is "we don't have this" -- show the gap.
- Load addresses, phone numbers or emails.
- Change a rule or skip a test to make numbers match.
- Fetch anything from cal-access.sos.ca.gov (it blocks bots; the lead opens
  PDFs by hand). The PDF *links* on the page are fine.
- Commit data files (`*.sqlite3`, `*.parquet`, the zip).
- Use `bd`; the lead tracks tasks with `tsk`.
