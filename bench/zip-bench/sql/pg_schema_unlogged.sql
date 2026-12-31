DROP TABLE IF EXISTS rcpt;
CREATE UNLOGGED TABLE rcpt (
  filing_id text, amend_id text, form_type text,
  naml text, namf text, namt text, nams text, city text, employer text,
  rcpt_date date, amount numeric(14,2), donor_name text
);
