CREATE EXTENSION IF NOT EXISTS pg_trgm;
DROP INDEX IF EXISTS rcpt_donor_trgm;
CREATE INDEX rcpt_donor_trgm ON rcpt USING gin (donor_name gin_trgm_ops);
SELECT pg_size_pretty(pg_relation_size('rcpt_donor_trgm')) AS index_size;
