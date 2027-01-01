CREATE INDEX filing_history_filer_idx ON filing_history_entries (filer_id, filing_date DESC, id DESC);
CREATE INDEX filing_history_filing_idx ON filing_history_entries (filing_id, amend_id);
