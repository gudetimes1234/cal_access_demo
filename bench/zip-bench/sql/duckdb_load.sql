SET threads = 16; SET memory_limit = '8GB';
CREATE OR REPLACE TABLE rcpt AS
SELECT FILING_ID AS filing_id, AMEND_ID AS amend_id, FORM_TYPE AS form_type,
       CTRIB_NAML AS naml, CTRIB_NAMF AS namf, CTRIB_NAMT AS namt, CTRIB_NAMS AS nams,
       CTRIB_CITY AS city, CTRIB_EMP AS employer,
       RCPT_DATE AS rcpt_date_raw, TRY(strptime(RCPT_DATE, '%m/%d/%Y %I:%M:%S %p'))::DATE AS rcpt_date,
       AMOUNT AS amount_raw, TRY_CAST(AMOUNT AS DECIMAL(14,2)) AS amount,
       trim(concat_ws(' ', CTRIB_NAML, CTRIB_NAMF)) AS donor_name
FROM 'data/narrow.parquet';
SELECT count(*) AS loaded,
       count(*) FILTER (WHERE rcpt_date IS NULL AND rcpt_date_raw IS NOT NULL AND rcpt_date_raw <> '') AS date_cast_failed,
       count(*) FILTER (WHERE amount IS NULL AND amount_raw IS NOT NULL AND amount_raw <> '') AS amount_cast_failed
FROM rcpt;
