-- Step 3: parse TSV, keep 12 columns, write Parquet. Rejects logged, never the raw line.
SET threads = 16;
SET memory_limit = '8GB';
CREATE TEMP TABLE raw AS
SELECT FILING_ID, AMEND_ID, FORM_TYPE, CTRIB_NAML, CTRIB_NAMF, CTRIB_NAMT, CTRIB_NAMS,
       CTRIB_CITY, CTRIB_EMP, RCPT_DATE, AMOUNT
FROM read_csv(getvariable('src'),
    delim = '\t', quote = '', escape = '', header = true, all_varchar = true,
    new_line = '\n', strict_mode = true,
    store_rejects = true, rejects_limit = 0);
COPY raw TO 'data/narrow.parquet' (FORMAT parquet);
SELECT 'loaded' AS k, count(*) AS n FROM raw
UNION ALL SELECT 'rejected_rows', count(DISTINCT line) FROM reject_errors
UNION ALL SELECT 'reject_entries', count(*) FROM reject_errors;
COPY (SELECT line, column_idx, column_name, error_type, error_message FROM reject_errors ORDER BY line)
  TO 'results/rejects.tsv' (FORMAT csv, DELIMITER '\t', HEADER);
