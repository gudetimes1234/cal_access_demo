CREATE INDEX donor_groups_amount_idx ON donor_groups (clean_cents DESC, id);
CREATE INDEX donor_groups_name_idx ON donor_groups (donor_name COLLATE NOCASE);
CREATE INDEX donor_groups_key_idx ON donor_groups (ctrib_naml, ctrib_namf, ctrib_city, ctrib_emp);
CREATE INDEX donor_groups_city_idx ON donor_groups (ctrib_city COLLATE NOCASE, clean_cents DESC);
CREATE INDEX donor_groups_emp_idx ON donor_groups (ctrib_emp COLLATE NOCASE, clean_cents DESC);
CREATE INDEX committee_totals_amount_idx ON committee_totals (clean_cents DESC);
CREATE INDEX committee_totals_name_idx ON committee_totals (name COLLATE NOCASE);
CREATE INDEX city_totals_amount_idx ON city_totals (clean_cents DESC);
CREATE INDEX employer_totals_amount_idx ON employer_totals (is_placeholder, clean_cents DESC);
