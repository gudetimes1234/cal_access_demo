-- Derived from the fixture's own contributions rows (same shape as load.sql).
INSERT INTO donor_groups (ctrib_naml, ctrib_namf, ctrib_city, ctrib_emp, donor_name, entity_cd, clean_cents, gift_count, flagged_count, recipient_count)
  SELECT c.ctrib_naml, c.ctrib_namf, c.ctrib_city, c.ctrib_emp,
         trim(coalesce(c.ctrib_namf, '') || ' ' || coalesce(c.ctrib_naml, '')), max(c.entity_cd),
         coalesce(sum(CASE WHEN c.unmatched_496_in_period = 0 AND c.possible_duplicate_496 = 0 THEN c.amount_cents END), 0),
         sum(c.unmatched_496_in_period = 0 AND c.possible_duplicate_496 = 0),
         sum(c.unmatched_496_in_period = 1 OR c.possible_duplicate_496 = 1),
         count(DISTINCT f.filer_id)
  FROM contributions c LEFT JOIN filings f ON f.filing_id = c.filing_id
  GROUP BY c.ctrib_naml, c.ctrib_namf, c.ctrib_city, c.ctrib_emp;
INSERT INTO committee_totals (filer_id, name, clean_cents, gift_count, flagged_count, donor_count, latest_rpt)
  SELECT f.filer_id, max(f.filer_naml),
         coalesce(sum(CASE WHEN c.unmatched_496_in_period = 0 AND c.possible_duplicate_496 = 0 THEN c.amount_cents END), 0),
         count(c.id), 0, count(DISTINCT c.ctrib_naml || '|' || coalesce(c.ctrib_namf, '')), max(f.rpt_date)
  FROM filings f LEFT JOIN contributions c ON c.filing_id = f.filing_id GROUP BY f.filer_id;
INSERT INTO city_totals (city, display_city, state, clean_cents, gift_count, donor_count)
  SELECT lower(trim(ctrib_city)), max(trim(ctrib_city)), max(ctrib_st), sum(amount_cents), count(*), count(DISTINCT ctrib_naml)
  FROM contributions WHERE trim(coalesce(ctrib_city, '')) <> '' GROUP BY 1;
INSERT INTO employer_totals (employer, display_employer, is_placeholder, clean_cents, gift_count, donor_count)
  SELECT coalesce(lower(trim(ctrib_emp)), ''), coalesce(max(trim(ctrib_emp)), '(blank)'),
         CASE WHEN coalesce(lower(trim(ctrib_emp)), '') IN ('', 'none', 'n/a', 'na', 'n.a.', 'retired', 'not employed', 'unemployed', 'not applicable', 'homemaker') THEN 1 ELSE 0 END,
         sum(amount_cents), count(*), count(DISTINCT ctrib_naml)
  FROM contributions GROUP BY 1;
