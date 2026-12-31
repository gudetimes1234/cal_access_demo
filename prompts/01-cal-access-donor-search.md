# Cal-Access donor search

## User
A curious Californian or local reporter with no campaign finance knowledge. Second user: a volunteer dev who wants to run it locally and send a PR.

## Situation
California publishes campaign finance data as a daily zip of tab-delimited files. There is no API.
- Data page: https://www.sos.ca.gov/campaign-lobbying/helpful-resources/raw-data-campaign-finance-and-lobbying-activity
- Zip: https://campaignfinance.cdn.sos.ca.gov/dbwebexport.zip
- Prior art: https://github.com/palewire/django-calaccess-raw-data
- Filing link: https://cal-access.sos.ca.gov/PDFGen/pdfgen.prg?filingid=<FILING_ID>&amendid=<AMEND_ID>

## Current behavior
The data is public but hard to search or understand. This repo is empty.

## Desired outcome
I type a donor's name, see who they gave to, how much and when, and click through to the original filing.

## Known facts from scanning the real files
- RCPT_CD: 63 columns, about 20,604,607 rows. CVR_CAMPAIGN_DISCLOSURE_CD: 86 columns, 727,758 rows.
- 1,635,192 receipt rows are dated 2023-2024, before amendments are resolved.
- 408 filings have a latest amendment with no receipt rows, while an earlier version has real gifts.
- LINE_ITEM restarts on each schedule, so it repeats across FORM_TYPE.
- Of 23,162 Form 496 rows, 22,276 match a Form A/C row and 886 don't. A Form 460 period covers 285 of those 886.

## Constraints
**Stack**
- Elixir, Phoenix LiveView, Ecto, Postgres in Docker. Check current docs before using an API.
- Ingest is one mix task: download, stage, classify, load, swap.

**Data**
- Use only RCPT_CD and CVR_CAMPAIGN_DISCLOSURE_CD. The recipient's name comes from the cover page.
- Load 2023-2024 only, by RCPT_DATE. Report row counts and database size before loading more.

**Loading**
- Split on tabs and treat quote marks as literal text. Handle invalid UTF-8. One bad row never fails a batch.
- Load both files into staging tables without unique indexes, using Postgres COPY. Clear a run's staging rows once its counts balance.
- Record the zip's SHA-256 on every run. Two runs must coexist, and an atomic switch picks which one the site reads.
- Use surrogate primary keys. Filings are unique on (run, filing_id). Contributions are unique on (run, filing_id, amend_id, form_type, line_item).

**Counting rules**
1. Pick each filing's highest AMEND_ID with receipt rows, using ALL its rows, before filtering by date, form type or memo code.
2. Receipt rows from other amendments are superseded.
3. Count form types A and C. Exclude I and F401A in their own bucket.
4. MEMO_CODE X is superseded. MEMO_CODE 0 counts normally. Report a count for each.
5. Form 496 (F496P3) rows, by whether a same-filer Form 460 period covers the date:
   - Covered, matches an A/C row: superseded.
   - Covered, no match: show as "reported on Form 496, not matched to a later filing", outside the subtotal.
   - Not covered, matches an A/C row: show as "possible duplicate", outside the subtotal.
   - Not covered, no match: count normally.
6. If a winning receipt version has no matching cover page, count it and show me samples.

**Row counts**
- Every row read lands in exactly one bucket, balanced separately for each file. Cover pages with no in-cycle receipts go in "not needed".
- The reject log stores file, line number, column and reason.

**Site**
- One search page with partial name matching, backed by a trigram index.
- Group results by name, city and employer. Label shared names "same name, may be different people".
- Every gift shows its amount, date, recipient and filing link.
- README gets a stranger running locally, and says this is unofficial.

## Never
- Never use fake or seeded data. Test fixtures must be copied from real rows.
- Never add Ash, Kafka, Broadway, Oban, accounts or an LLM feature.
- Never double-count a gift, or merge two gifts just because name, date and amount match.
- Never claim two matching names are the same person.
- Never store or show street addresses or phone numbers, including in the reject log.
- Never silently drop a row, or hide a gift because we're unsure about it. Label it.
- Never log a key collision as a bad row. Stop and show me.
- Never loosen a count check or add a catch-all bucket to make it pass.
- Never deploy, push or create paid resources without asking me.

## Examples
**Amendments**
- Input: an original filing and amendment 1 both list the same $500 gift.
- Good: show $500 once, from amendment 1.
- Bad: show $1,000.
- Why: the amendment restates the gift, so adding both invents money.

**Same name**
- Input: "Maria Garcia" appears in Fresno (teacher) and San Diego (attorney).
- Good: two groups, labeled "same name, may be different people".
- Bad: one profile with a combined total.
- Why: a wrong merge accuses a real person of donations they didn't make.

**Form 496**
- Input: a $52.40 Form 496 gift falls in a period covered by a Form 460, but isn't listed there.
- Good: show it with the label, outside the subtotal.
- Bad: drop it, or add it to the total.
- Why: dropping it hides a real record. Adding it might count the money twice.

**Bad rows**
- Input: a row has 56 columns instead of 63.
- Good: reject it, and log the line number and reason.
- Bad: pad the missing columns and load it.
- Why: its fields are shifted, so the "donor" and "amount" would be fiction.

**Counts don't balance**
- Input: the row counts are off by 312.
- Good: stop, and show which rows have no bucket.
- Bad: add an "other" bucket.
- Why: the check exists to catch lost gifts.

## Non-goals
Lobbying data, spending, charts, CSV export, federal data, filing anything, replacing Cal-Access, visual polish.

## Evidence
What would prove this works? Before calling it done, show me:
1. Row counts by bucket for each file, and whether each file balances.
2. The Form 496 "possible duplicate" count and the missing cover page count, with samples.
3. Two runs on the same zip that match on rows loaded and total amount.
4. Filing 2827541 showing the corrected $250 and $250 gifts, not the original $500.
5. Three PDF links with the expected donor, date and amount, for me to check by hand.
6. Database size.

Plan first. List what you verified in the real files and what you're still assuming.
