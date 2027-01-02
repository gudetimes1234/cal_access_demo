# Contributor committee IDs — checker packet

Rule in words: the committee page's "Contributor ID" column is RCPT_CD.CMTE_ID
as the filer typed it; it links to the committee the state's registry
(FILERNAME_CD, or FILER_XREF_CD old->new) lists under that id. Blank stays
blank. Nothing is inferred from names. Full rule: docs/rules.md, "Contributor
committee IDs".

Raw tables: RCPT_CD (CMTE_ID), FILERNAME_CD, FILER_XREF_CD. Numbers: 47,063
of 1,147,591 gifts carry an id; 19,667 direct + 26,607 xref = 46,274
resolved; 789 unresolved.

## 10 gifts to check by hand against the PDF

For each: open the PDF, find Schedule A (or C), the transaction id / date /
name, and read the "Committee ID" box next to the contributor. Ours is the
CMTE_ID column; "links to" is the committee page the id opens.

| # | PDF | Tran ID | Date | Contributor as filed | Amount | CMTE_ID as filed | Links to (filer id, name) |
|---|---|---|---|---|---|---|---|
| 1 | https://cal-access.sos.ca.gov/PDFGen/pdfgen.prg?filingid=2834751&amendid=2 | INC201 | 2023-06-23 | California Federation of Teachers COPE Small Contributor Committee | $1,500.00 | 741857 | 1018449, California Federation of Teachers, COPE (via xref) |
| 2 | https://cal-access.sos.ca.gov/PDFGen/pdfgen.prg?filingid=2956643&amendid=2 | INC788 | 2024-07-01 | Physician Association of California (PAC) PAC | $1,500.00 | 1464730 | 1464730, same name (direct) |
| 3 | https://cal-access.sos.ca.gov/PDFGen/pdfgen.prg?filingid=2827100&amendid=0 | INC7 | 2023-01-30 | California American Council of Engineering Companies PAC | $1,500.00 | 990462 | 1076049, California Mortgage Association PAC (via xref) — **looks like a filer typo; check what the PDF box says** |
| 4 | https://cal-access.sos.ca.gov/PDFGen/pdfgen.prg?filingid=2873137&amendid=0 | A-3055 | 2023-09-28 | California Hemp Council PAC | $3,000.00 | 1416795 | 1416795, same name (direct) |
| 5 | https://cal-access.sos.ca.gov/PDFGen/pdfgen.prg?filingid=2833591&amendid=1 | INC97 | 2023-05-15 | California Hospital Association PAC Sponsored by CAHHS | $1,500.00 | 790773 | 1026634, California Hospitals PAC (via xref) |
| 6 | https://cal-access.sos.ca.gov/PDFGen/pdfgen.prg?filingid=3012615&amendid=0 | INC1760 | 2024-12-16 | Keith Carson for Alameda County Supervisor 2024 | $250.00 | 890744 | 1048152, Carson for Alameda County Supervisor 2016 (via xref) |
| 7 | https://cal-access.sos.ca.gov/PDFGen/pdfgen.prg?filingid=2871299&amendid=0 | INC838 | 2023-07-14 | Professional Engineers in California Government PECG-PAC | $1,000.00 | 822501 | 1034589, EFFORT, a PAC for PECG (via xref) |
| 8 | https://cal-access.sos.ca.gov/PDFGen/pdfgen.prg?filingid=2971906&amendid=1 | NON1750 | 2024-09-24 | ACLU of Northern California Issues Committee | $17.00 | 1423278 | 1423278, same name (direct) |
| 9 | https://cal-access.sos.ca.gov/PDFGen/pdfgen.prg?filingid=2956139&amendid=0 | INC1435 | 2024-08-14 | California Teachers Assn. Assn. For Better Citizenship | $500.00 | 741941 | 1018473, California Teachers Association/Association for Better Citizenship (via xref) |
| 10 | https://cal-access.sos.ca.gov/PDFGen/pdfgen.prg?filingid=2934029&amendid=1 | INC1294 | 2024-04-11 | Sheet Metal Workers 104 District 2 Small Contributor | $5,400.00 | 882292 | 1047153, Sheet Metal Workers 104 District 2 SCC (via xref) |

Page numbers: not checked. The state site refuses fetches from this machine,
so these were not opened here; the rows were picked at random
(`USING SAMPLE reservoir(10 ROWS) REPEATABLE (7)`) from the resolved set.
