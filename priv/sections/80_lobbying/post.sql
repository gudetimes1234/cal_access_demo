CREATE INDEX lobby_payments_filer_idx ON lobby_payments (filer_id, side, amount_cents DESC);
CREATE INDEX lobby_payments_other_idx ON lobby_payments (other_filer_id, side);
CREATE INDEX lobby_payments_filing_idx ON lobby_payments (filing_id);
CREATE INDEX lobby_filers_kind_idx ON lobby_filers (kind, total_cents DESC);
CREATE INDEX lobby_filers_name_idx ON lobby_filers (name COLLATE NOCASE);
CREATE INDEX lobby_pairs_firm_idx ON lobby_pairs (firm_filer_id);
CREATE INDEX lobby_pairs_emp_idx ON lobby_pairs (employer_filer_id);
CREATE INDEX lobby_filings_filer_idx ON lobby_filings (filer_id, thru_date DESC);
