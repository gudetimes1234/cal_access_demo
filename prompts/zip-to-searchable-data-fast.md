# Zip to searchable data, fast

## User
Me, a data engineer who wants to know where the time goes.

## Situation
A 1.6GB zip holds RCPT_CD.TSV: 3.6GB, 20.6M rows, 63 tab-separated columns. Look for a cached copy of dbwebexport.zip on this machine first. If there isn't one, download it from https://campaignfinance.cdn.sos.ca.gov/dbwebexport.zip

## Current behavior
My existing pipeline takes about an hour, and I don't know which step is slow.

## Desired outcome
One command goes from zip to a datastore where I can search part of a donor's name.
- Load: under 5 minutes, not counting the download.
- Search: under 1 second.

If this machine can't hit that, show me what's stopping it.

## Constraints
- Use whatever tools are fastest. No web app or framework.
- First, report CPU cores, free memory, disk type, free disk space, and anything heavy already running.
- Time each step alone, in this order:
  1. Unzip only RCPT_CD.TSV
  2. Read the file and count lines, doing nothing else
  3. Parse it and keep only the columns needed for search: donor name, city, employer, date, amount, filing ID, amendment ID, form type
  4. Write to the datastore
  5. Build the search index
  6. Run three searches
- Step 2 is the speed floor. Compare every later step to it.
- Try DuckDB first, then Postgres with COPY. Use the same rows and columns for both.
- Fix the slowest step, one change at a time, and re-time it after each change.
- Check current docs before using a tool's options.

## Never
- Never guess why something is slow. Show the timing that proves it.
- Never change two things at once.
- Never skip rows silently. Report rows read, loaded and rejected.
- Never let any step run past 10 minutes. Stop it and tell me what it was doing.
- Never touch my existing project, its database or anything it's running.

## Example
- Input: loading takes 12 minutes.
- Good: "Reading took 20 seconds, parsing 40, writing 11 minutes. The index was updating on every row. Building it after the load cut writing to 1 minute."
- Bad: "It's slow because 20M rows is a lot of data."
- Why: the first names a cause I can fix. The second is a guess that sounds like an answer.

## Non-goals
Amendments, duplicate gifts, correct totals, other files, a UI, deployment.

## Evidence
1. A table: step, seconds, and rows per second.
2. The slowest step before and after each change.
3. DuckDB vs Postgres: load time, search time, size on disk.
4. One paragraph: what most likely made my old pipeline slow, and how sure you are.
