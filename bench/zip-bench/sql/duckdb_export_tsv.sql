SET threads = 16;
-- Postgres text cannot hold NUL (0x00). Rows with a NUL in any kept column are written to a counted reject file, never silently dropped.
CREATE TEMP VIEW has_nul AS
SELECT *, (position(chr(0) IN concat_ws('', filing_id, amend_id, form_type, naml, namf, namt, nams, city, employer, donor_name)) > 0) AS nul
FROM rcpt;
COPY (SELECT filing_id, amend_id, form_type, naml, namf, namt, nams, city, employer, rcpt_date, amount, donor_name
      FROM has_nul WHERE NOT nul) TO 'data/narrow.tsv' (FORMAT csv, DELIMITER '\t', HEADER false, QUOTE '"', ESCAPE '"', NULLSTR '');
COPY (SELECT filing_id, amend_id, 'NUL byte in a kept column' AS reason FROM has_nul WHERE nul)
  TO 'results/pg_rejects_nul.tsv' (FORMAT csv, DELIMITER '\t', HEADER);
SELECT count(*) FILTER (WHERE NOT nul) AS exported, count(*) FILTER (WHERE nul) AS rejected_nul FROM has_nul;
