# Cal-Access donor search

## User
A curious Californian or local reporter with no campaign finance knowledge. Second user: a volunteer dev who wants to run it locally and send a PR.

## Situation
California publishes campaign finance data as a daily zip of tab-delimited files:
https://www.sos.ca.gov/campaign-lobbying/helpful-resources/raw-data-campaign-finance-and-lobbying-activity
Prior art for loading it: https://github.com/palewire/django-calaccess-raw-data

## Current behavior
The data is public but hard to search or understand. This repo is empty.

## Desired outcome
Tonight: I type a donor's name, see who they gave to, how much and when, and click through to the original filing.

## Constraints
- Elixir, Phoenix LiveView, Ecto, Postgres. Check current docs before using an API.
- Ingest is a rerunnable batch job: download, load, swap. Running it twice gives the same totals.
- Start with one election cycle. Report the row count and database size before loading more.
- Inspect the real files and the official field guide before designing the schema. My guess is that you need RCPT_CD, CVR_CAMPAIGN_DISCLOSURE_CD and FILERNAME_CD. Verify that.
- Stream the files from disk. Log and count rejected rows.
- Every amount shows its source filing ID and link.
- README gets a stranger running locally, and says this is unofficial.

## Never
- Never use fake or seeded data in the app. Small test fixtures must be copied from real rows.
- Never add Ash, Kafka, Broadway, Oban, accounts or an LLM feature.
- Never silently drop a bad row.
- Never double-count amended filings.
- Never claim two matching names are the same person.
- Never display donor street addresses or phone numbers.
- Never deploy, push or create paid resources without asking me.

## Examples
**Amendments**
- Input: a filing has an original and amendment 1, both listing the same $500 gift.
- Good: show $500 once, from the latest amendment.
- Bad: show $1,000.
- Why: an amendment restates the filing, so adding both invents money.

**Same name**
- Input: "Maria Garcia" appears in Fresno (teacher) and San Diego (attorney).
- Good: separate rows with city and employer, labeled "same name, may be different people."
- Bad: one profile with a combined total.
- Why: a wrong merge accuses a real person of donations they didn't make.

**Bad rows**
- Input: a row has a broken date.
- Good: log the file, line and reason, then add it to the rejected count.
- Bad: skip it, or guess the date.
- Why: people can only trust totals if they know what's missing.

## Non-goals
Lobbying data, spending, charts, CSV export, filing anything, replacing Cal-Access, visual polish.

## Evidence
What would prove this works? Before calling it done, show me:
1. Three donor searches, with each amount checked against its original filing.
2. One amended filing counted once.
3. Matching totals from two ingest runs.
4. Rows read, loaded and rejected.

Plan first. List what you verified in the real files and what you're still assuming.
