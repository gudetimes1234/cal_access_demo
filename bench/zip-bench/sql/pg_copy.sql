COPY rcpt FROM '/data/narrow.tsv' (FORMAT csv, DELIMITER E'\t', QUOTE '"', ESCAPE '"', NULL '');
SELECT count(*) AS loaded FROM rcpt;
