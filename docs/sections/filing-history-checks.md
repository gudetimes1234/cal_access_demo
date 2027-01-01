# Checker packet: filing history

## The rule, in words

Every filing a committee or candidate has submitted, newest first, one row
per amendment. Source: `FILER_FILINGS_CD` (the per-filer filing index).
`FILING_SEQUENCE` is the amendment number (0 = original). Rows with
`STMNT_TYPE` 10005 ("LOG") or 10006 ("LOG/AMENDMENT") are excluded: they are
internal index bookkeeping, not real filings -- of 838,583 such rows across
the whole export, only 72 have any matching row in
`CVR_CAMPAIGN_DISCLOSURE_CD` at all. `is_latest` = the row whose `amend_id`
is the highest for that `filing_id`.

Only filings from 2015-01-01 on are loaded (the full history measured
238.9 MB for the table plus its two indexes, over the 150 MB section
budget; falling back to 2015+ brought it to 101.3 MB). The page says so
("Filings since 2015; older ones on cal-access.sos.ca.gov").

## The raw tables compared

| Source | Rows | Distinct filing_id | Notes |
|---|---|---|---|
| `FILER_FILINGS_CD` | 2,966,450 | 2,717,944 | chosen: per-filer, has the amendment number and both filing/report dates |
| `FILINGS_CD` | 2,721,336 | 2,721,336 (all unique) | no `FILER_ID`, no amendment number -- used only to confirm `FILING_TYPE` ('22005'='AMS' matches the LOG rows we exclude) |
| `CVR_CAMPAIGN_DISCLOSURE_CD` | 727,755 | 652,889 | only e-filed campaign cover pages -- misses every F497/F601-F645/etc filing type entirely |
| `EFS_FILING_LOG_CD` | (no `FILING_ID` column) | n/a | a submission-processing log, not a per-filer index; not usable here |

After excluding LOG rows: 2,127,867 rows, 1,938,566 distinct filing_id,
187,198 distinct filer_id, dates from 1900 to 2026. 0 duplicate
`(filer_id, filing_id, amend_id)` rows in the source. 10,245 filing_ids
(0.5%) have a different `FORM_ID` or `FILER_ID` across their own
amendments -- each row is still listed as its own row, never normalized.
1,564 filing_ids have a gap in their amendment sequence (e.g. 0, 2) --
`is_latest` is unaffected since it only compares the amend_ids present.

After the 2015+ fallback: 871,993 rows loaded, 61.1 MB table + 25.97 MB
+ 14.21 MB indexes = 101.3 MB.

## Cross-check against `filings`

Every `(filing_id, amend_id)` pair in the existing `filings` table (gift
filings, 9,360 rows) should appear in `filing_history_entries`: 9,359 of
9,360 do (99.99%). The one miss is filing 1025485/0 (filer 1256034, report
date 2004-07-10) -- it predates the 2015-01-01 cutoff, exactly the gap the
fallback creates, not a bug in the rule.

## State's own summary total

None -- `filing_history_entries` is an index (filing id, form, dates); it
carries no dollar amounts to compare against a filing's reported total.
Same situation as the `filers` table.

## 3 numbers for a human to check

1. **Filer 1457476** (CASTILLO FOR ASSEMBLY 2024): we list **35** filings
   since 2015. Newest: filing 3079766, amendment 1, Form 460, filed
   2026-01-27. Note: a second filing (3058801, amendment 2, also Form 460)
   shares that same date; if the real site sorts ties differently it may
   show 3058801 as "newest" instead. PDF:
   https://cal-access.sos.ca.gov/PDFGen/pdfgen.prg?filingid=3079766&amendid=1
2. **Filer 1287846** (ActBlue California): we list **658** filings since
   2015. Newest: filing 3214064, amendment 0, Form 460, filed 2026-10-20.
   PDF: https://cal-access.sos.ca.gov/PDFGen/pdfgen.prg?filingid=3214064&amendid=0
3. **Filer 1450001** (Leticia Castillo, candidate): we list **1** filing
   since 2015. It is filing 2819386, amendment 0, Form 410, filed
   2023-06-16. PDF:
   https://cal-access.sos.ca.gov/PDFGen/pdfgen.prg?filingid=2819386&amendid=0

The human compares the filing count and the newest filing against the real
site's "Electronic Filings" tab for each filer -- this packet only states
what we built, never "checked against official filings" (docs/sections.md).
