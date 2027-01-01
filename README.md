# CalAccess donor search

Type part of a California political donor's name, see who they gave to, how
much and when, and click through to the original filing on the Secretary of
State's site.

**Unofficial.** This project is not affiliated with, endorsed by, or maintained
by the California Secretary of State. The data comes from the public
[CAL-ACCESS export](https://campaignfinance.cdn.sos.ca.gov/dbwebexport.zip);
the search page and the rules that decide which rows count are ours.

**The totals have not been fully checked against the official filings.** Every
gift shown links to the PDF it came from so you can check it yourself. The
load reports how many rows went into each bucket and why, and it halts on any
mismatch rather than guessing. Gifts the rules are unsure about (certain Form
496 late-contribution reports) are shown with a label and kept out of every
subtotal.

Part of [We Could've Built That](https://wecouldhavebuiltthat.github.io/projects/cal-access-replacement/).

## What it does

- One search box. Every word you type must appear somewhere in the donor's
  first or last name, so `frank nelson`, `nelson frank` and `nelson` all work.
- Results are grouped by name, city and employer. The same name under
  different cities or employers is labelled "same name, may be different
  people"; we never claim two matching names are one person.
- Shows at most 50 donor groups and says so when there are more.
- Only the 2023–2024 cycle for now.

## Run it locally

You need Elixir 1.17+ with OTP 26+, Docker (for Postgres), and about 20 GB of
free disk during the load (1.6 GB zip, 4 GB extracted, 11 GB in Postgres).

```sh
git clone https://github.com/gudetimes1234/cal_access_demo.git
cd cal_access_demo
docker compose up -d        # Postgres 17 on localhost:5432, user/password postgres
mix setup                   # deps, database, assets
```

### Load the data

```sh
mix calaccess.extract_tables --zip /path/to/dbwebexport.zip   # once per zip checksum, ~90s, all 80 tables
mix calaccess.duckdb_ingest --zip /path/to/dbwebexport.zip --skip-convert  # classify + load, ~2 min
```

`extract_tables` reads the whole export zip exactly once per SHA-256 and
converts every `.TSV` table to Parquet in `tmp/parquet-lake/<sha256>/` (a
second run against the same zip is a no-op — delete that directory's
`_SUCCESS` marker to force it again). `duckdb_ingest` then classifies the two
tables the site actually uses (`RCPT_CD`, `CVR_CAMPAIGN_DISCLOSURE_CD`) with
the exact same counting rules as the Postgres path below, and loads only the
`loaded` rows into Postgres with `COPY`. Together these take **about 3
minutes**, verified row-by-row against the original Postgres pipeline (zero
diffs on every shared column of both `filings` and `contributions`). A future
page that needs another table (`EXPN_CD`, `FILER_LINKS_CD`, ...) reads it
straight out of the same lake — the zip is never touched again.

The original path still exists and is what produced the numbers below; it's
the one with an hour-long track record, kept as the comparison baseline until
more of the site is moved onto the lake:

```sh
mix calaccess.ingest --cycle 2023-2024
```

This downloads the 1.6 GB export zip into `tmp/calaccess/` (or pass
`--zip /path/to/dbwebexport.zip` if you already have it), extracts the two
files it needs, loads them into staging tables, resolves amendments, classifies
every row and activates the run. **It takes 1–3 hours** on this machine
(1:21:07 and 2:56:38 logged for two runs, 1:20:28 for a fresh clone — none
measured in isolation, each overlapped with another ingest running at the same
time), almost all of it in Postgres.

When it finishes it prints a report. For the export dated 2026-12-29 (SHA-256
`d87ea426…541d`) the active run holds **1,147,580 gifts totalling
$1,634,253,739.17**, of which 304 gifts worth $3,665,474.68 are flagged as
uncertain and excluded from subtotals. 164 lines (162 in `RCPT_CD`, 2 in
`CVR_CAMPAIGN_DISCLOSURE_CD`) are dropped before either pipeline sees them --
each contains a literal NUL byte, which Postgres can't store in a text
column. Of those, 5 gift lines fall in the 2023-2024 cycle, totalling $730.00.

**Accuracy check:** one filing -- 2827541, amendment 1 -- has been checked by
hand against its own PDF. All 30 gifts matched, and its reported Schedule A
and Schedule C totals on the committee page matched `SMRY_CD` exactly
($5,595.91 monetary, $4,897.00 nonmonetary, $10,492.91 combined). That is one
filing, not the whole dataset -- nothing else here has been hand-verified yet.

### Search

```sh
mix phx.server
```

Open <http://localhost:4000>. Set `PORT=4010` if 4000 is taken.

### Point at a different database

`config/dev.exs` reads the standard `PGHOST`, `PGPORT`, `PGUSER`, `PGPASSWORD`
and `PGDATABASE` variables; the defaults match `docker-compose.yml`.

## Tests

```sh
mix test
```

## Layout

| Path | What |
|---|---|
| `lib/cal_access/ingest/` | Postgres ingest: staging COPY, amendment resolution, bucket rules, count invariants |
| `lib/cal_access/search.ex` | The search query |
| `lib/cal_access_web/live/donor_search_live.ex` | The one page |
| `lib/mix/tasks/calaccess.duckdb_ingest.ex`, `priv/duckdb_ingest/` | DuckDB classification spike (same rules, ~1 minute) |
| `bench/zip-bench/` | Zip-to-searchable timing harness and measured results |
| `prompts/` | The briefs that drove each stage |
| `docs/` | Design notes |

## Privacy

The export's phone, fax and email columns are dropped before staging. The
final tables keep only each donor's name, city, state, employer and occupation.
Raw rejected lines are never written to the reject log, only the line number,
column and reason.

## License

Apache 2.0 — see [LICENSE](LICENSE).
