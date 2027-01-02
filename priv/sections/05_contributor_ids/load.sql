-- Rule (docs/rules.md, "Contributor committee IDs"): take CMTE_ID as filed
-- from the same RCPT_CD row the gift came from (matched on filing, amendment,
-- form, line item and transaction id -- the key `contributions` was loaded
-- by). Resolve it to a filer the way every section does
-- (docs/sections.md "Filer ids"): a direct filers match first, else the
-- state's own FILER_XREF_CD old-to-new table. Anything else stays unresolved
-- and is shown as plain text. No amendment logic of its own: the gift row
-- already is the winning amendment.
CREATE OR REPLACE TEMP TABLE rcpt_cmte AS
SELECT trim(FILING_ID) AS filing_id, try_cast(AMEND_ID AS INTEGER) AS amend_id,
       trim(FORM_TYPE) AS form_type, trim(LINE_ITEM) AS line_item,
       coalesce(trim(TRAN_ID), '') AS tran_id, trim(CMTE_ID) AS cmte_id
FROM read_parquet(getvariable('parquet_dir') || '/rcpt_cd.parquet')
WHERE nullif(trim(CMTE_ID), '') IS NOT NULL;

CREATE OR REPLACE TEMP TABLE matched AS
SELECT c.id AS contribution_id, r.cmte_id
FROM sq.contributions c
JOIN rcpt_cmte r
  ON r.filing_id = c.filing_id AND r.amend_id = c.amend_id
 AND r.form_type = c.form_type AND r.line_item = c.line_item
 AND r.tran_id = coalesce(c.tran_id, '');

-- One RCPT_CD row per gift, or the join key is wrong: halt rather than load.
SELECT CASE WHEN (SELECT count(*) FROM matched) <> (SELECT count(DISTINCT contribution_id) FROM matched)
  THEN error('BUILD HALTED: a gift matched more than one RCPT_CD row') END;

INSERT INTO sq.contributor_ids (contribution_id, cmte_id, filer_id)
SELECT m.contribution_id, m.cmte_id,
       coalesce(f.filer_id, x.filer_id)
FROM matched m
LEFT JOIN sq.filers f ON f.filer_id = m.cmte_id
LEFT JOIN sq.filer_xrefs x ON x.xref_id = m.cmte_id
ORDER BY m.contribution_id;
