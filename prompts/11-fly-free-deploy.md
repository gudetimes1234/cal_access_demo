# Change of plan: SQLite, and no paid database

This replaces the earlier Fly prompt. I want to pay $0, so usage must stay under Fly's free $5 a month.

## First: what already exists?
List every Fly app, machine, volume and database created for this project, with its cost. If a Postgres database was created, give me the exact command to remove it and wait for my yes.

## Desired outcome
DuckDB builds one SQLite file on my laptop. The Phoenix app ships with that file and reads from it. No Postgres, locally or on Fly.

## Stage 1: switch to SQLite
1. Finish any open test and publishing work from the earlier prompt first.
2. On a new branch, have DuckDB write the finished filings, contributions and committee totals to SQLite. Check current docs for DuckDB's SQLite support and ecto_sqlite3.
3. Use SQLite's FTS5 trigram index for name search. It needs 3 or more characters per word, so handle "jo smith" without missing results.
4. Open the file read-only in the app.
5. Keep local Postgres until SQLite matches it: 1,147,580 gifts, $1,634,253,739.17, zero row differences, and the same results for 10 searches.
6. Update the README: no Docker, one build command, one run command.
7. If every test passes and there are no secrets or data files in git, merge and push.

## Stage 2: deploy
1. Use one app and one machine, 512MB or less, that sleeps when idle.
2. Put the SQLite file inside the Docker image, so each deploy carries its own data and undoing a bad one means redeploying the last image. Check the file size against Fly's image limit. If it doesn't fit, show me options.
3. Block bots from search and paged results, and set a query time limit.
4. Show a "data as of" date and the unofficial notice on every page.
5. Estimate the monthly cost if the app never slept. Continue only if it's under $5.
6. Deploy with the Fly CLI. Check status and logs, then test the public site in Chrome. If something fails, find the cause, make one fix and repeat.

## It's done when all of these pass on the public URL
- "frank nelson" finds his $250 gift with the right PDF link.
- Filing 2827541 shows $10,492.91 on its committee page.
- The ActBlue page loads and paging works.
- Counts and totals match my laptop.
- The first visit after sleeping works. Tell me how long it takes.
- The logs show no errors or memory crashes.

## Stop and ask me if
- anything would cost money beyond the free $5
- Fly wants a card, password or code
- the same problem survives 3 different fixes
- a fix means deleting something, changing a counting rule or skipping a test

## Never
- Never create a database, a volume, a second machine or a dedicated IP on Fly.
- Never commit the SQLite file. Make sure .dockerignore lets it into the image anyway.
- Never include addresses, phone numbers or reject logs in the SQLite file.
- Never put secrets in git or the image, or print them.
- Never touch my other Fly apps.

## Example
- Input: the app runs out of memory at 512MB.
- Good: find the query loading too many rows and fix it.
- Bad: move to a 2GB machine.
- Why: a bigger machine hides the problem and breaks the $0 goal.

## When you're done, give me
1. The public URL and screenshots
2. The list of tries and fixes
3. The SQLite file size, search times and monthly cost
4. Two PDF checks, with links, page numbers and exact numbers: one large committee, and one Form 496 gift dropped as a duplicate

Stop before candidate pages.
