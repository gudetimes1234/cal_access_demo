CREATE INDEX expenditures_filer_idx ON expenditures (filer_id, expn_date DESC, id DESC);
CREATE INDEX contributions_made_filer_idx ON contributions_made (filer_id, expn_date DESC, id DESC);
CREATE INDEX cash_on_hand_filer_idx ON cash_on_hand (filer_id, rpt_date DESC);
CREATE INDEX schedule_d_totals_filer_idx ON schedule_d_totals (filer_id, rpt_date DESC);
