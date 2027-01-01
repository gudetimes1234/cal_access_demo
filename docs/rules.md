# Counting rules, one section at a time

Each parity section (see `docs/parity.md`) gets its own entry here before any
code is written against it: how amendments behave in that table, which rows
count, which don't, and why. Never assume a new table behaves like
`RCPT_CD`/`CVR_CAMPAIGN_DISCLOSURE_CD` — check it first.

The existing gift-loading rule (contributions received) lives in
`lib/cal_access/ingest/rules.ex` and `priv/duckdb_ingest/02_classify.sql`,
not duplicated here.

No sections built from this epic yet. The next entry goes here when
candidate pages (`FILER_LINKS_CD`) are ready to build.
