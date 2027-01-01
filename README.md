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

You need Elixir 1.17+ with OTP 26+, plus two command-line tools the build
uses: [DuckDB](https://duckdb.org/docs/installation/) (`duckdb`) and
`sqlite3`. No database server. About 12 GB of free disk during the build
(1.6 GB zip, 5 GB of Parquet, scratch), 311 MB afterwards.

```sh
git clone https://github.com/gudetimes1234/cal_access_demo.git
cd cal_access_demo
mix setup                   # deps and assets
```

### Build the data (one command)

```sh
curl -LO https://campaignfinance.cdn.sos.ca.gov/dbwebexport.zip   # 1.6 GB, skip if you have it
mix calaccess.build_sqlite --zip dbwebexport.zip
```

This reads the whole export zip once per SHA-256 into Parquet
(`tmp/parquet-lake/<sha256>/`, all 80 tables, a no-op the second time),
classifies `RCPT_CD`/`CVR_CAMPAIGN_DISCLOSURE_CD` in DuckDB, and writes one
read-only SQLite file, `priv/data/calaccess.sqlite3`, with the loaded gifts,
their filings, each filing's reported Schedule A/C totals from `SMRY_CD`, an
FTS5 trigram index over donor names, and a `meta` table with the data-as-of
date and every row count. **About 2.5 minutes** on a laptop; it prints the
time per step and the counts at the end. The file is git-ignored; the Docker
image copies it in.

For the export dated 2026-12-29 (SHA-256 `d87ea426…541d`) the file holds
**1,147,591 gifts totalling $1,629,632,126.89**, of which 304 gifts worth
$3,665,474.68 are flagged as uncertain and excluded from subtotals. These are
the numbers under the filing-period date rule adopted 2027-01-01
(`docs/rules.md`, "Gift dates"): a filing whose valid reporting period lies
inside 2023-2024 keeps every gift, one whose period lies outside drops every
gift, and only blank or broken periods fall back to each gift's own date.
Gifts whose date falls outside their filing's period are shown as filed with
"(may be a typo)"; 160 such gifts. Before that rule the file held 1,147,580
gifts totalling $1,634,253,739.17, which matched the original Postgres
pipeline row for row (zero differences in both directions on every column of
`contributions` and `filings`, and identical results for ten searches); the
rule change added 27 gifts ($13,015.93) and removed 16 ($4,634,628.21, 15 of
them single stray rows on filings for other cycles). 164 lines (162 in `RCPT_CD`, 2 in
`CVR_CAMPAIGN_DISCLOSURE_CD`) are dropped before classification -- each
contains a literal NUL byte. Of those, 5 gift lines fall in the 2023-2024
cycle, totalling $730.00.

Pages: `/` donor search plus browse lists (biggest donors, top committees,
biggest gifts, measures, browse by, Surprise me), `/donors` (sort, page,
`city=`, `employer=`), `/donors/:id` (one donor, gifts grouped by
recipient), `/committees`, `/cities`, `/employers`, `/parties`,
`/candidates` (office -> district -> person), `/search` advanced search
(donor, employer, city, recipient, amount, date), `/committees/:id`,
`/candidates/:id`, `/filings/:id`, `/late`, `/measures` (statewide props
with official titles, local measures), `/measures/:key` (Support and
Oppose side by side, never added), `/lobbying`, `/lobbying/firms[/:id]`,
`/lobbying/employers[/:id]` (Form 625 and 635 payments, both sides shown,
never added), `/surprise`, `/status`.

Donors are grouped by name, city and employer compared without regard to
capitals or spacing. Nothing looser: "Reed Hastings / Santa Cruz / Netflix"
and "REED HASTINGS / SANTA CRUZ / NETFLIX" are one donor; a different
employer spelling is a different row.

**Accuracy check:** one filing -- 2827541, amendment 1 -- has been checked by
hand against its own PDF. All 30 gifts matched, and its reported Schedule A
and Schedule C totals on the committee page matched `SMRY_CD` exactly
($5,595.91 monetary, $4,897.00 nonmonetary, $10,492.91 combined). That is one
filing, not the whole dataset -- nothing else here has been hand-verified yet.

### Run the site (one command)

```sh
mix phx.server
```

Open <http://localhost:4000>. Set `PORT=4010` if 4000 is taken. Point at a
different file with `CALACCESS_DB=/path/to/calaccess.sqlite3`. The app opens
the file read-only; nothing it does can change the data.

## Tests

```sh
mix test
```

`mix test` first builds a small fixture (`tmp/test_fixture.sqlite3`) from the
real schema and filing 2827541's hand-checked gifts, so the suite needs the
`sqlite3` CLI but no server.

## Layout

| Path | What |
|---|---|
| `lib/mix/tasks/calaccess.build_sqlite.ex` | The one build command |
| `lib/mix/tasks/calaccess.extract_tables.ex` | Zip -> Parquet, every table, once per checksum |
| `priv/duckdb_ingest/02_classify.sql` | The counting rules: amendment resolution, buckets, Form 496 handling, count invariants |
| `priv/duckdb_ingest/03_load_sqlite.sql`, `priv/sqlite/` | Writing the SQLite file, its schema, indexes and FTS |
| `lib/cal_access/ingest/rules.ex` | Cycle ranges, bucket names and the Form 496 decision table, with tests |
| `lib/cal_access/search.ex`, `lib/cal_access/filers.ex` | The search and committee-page queries |
| `lib/cal_access_web/live/` | The two pages |
| `bench/zip-bench/` | Zip-to-searchable timing harness and measured results |
| `prompts/` | The briefs that drove each stage |
| `docs/` | Design notes |

## Privacy

The SQLite file keeps only each donor's name, city, state, employer and
occupation -- no street addresses, phone, fax or email columns, and no reject
log or raw lines. The Parquet lake under `tmp/` does hold the full export;
it never leaves your machine.

## License

Apache 2.0 — see [LICENSE](LICENSE).
