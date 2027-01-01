CREATE INDEX late_contributions_filer_idx ON late_contributions (filer_id, rpt_date DESC);
CREATE INDEX late_contributions_rpt_idx ON late_contributions (rpt_date DESC);
CREATE INDEX late_ie_filer_idx ON late_independent_expenditures (filer_id, rpt_date DESC);
CREATE INDEX late_ie_rpt_idx ON late_independent_expenditures (rpt_date DESC);
CREATE INDEX late_slate_filer_idx ON late_slate_mailer_payments (filer_id, rpt_date DESC);
CREATE INDEX late_slate_rpt_idx ON late_slate_mailer_payments (rpt_date DESC);
