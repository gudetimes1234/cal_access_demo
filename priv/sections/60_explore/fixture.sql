-- Derived from the fixture's own contributions rows (same shape as load.sql).
-- Folding: lower, trim, collapse spaces (SQLite has no regexp here, so the
-- fixture folds with lower(trim()) only; the fixture has no double spaces).
INSERT INTO donor_groups (name_key, city_key, emp_key, ctrib_naml, ctrib_namf, ctrib_city, ctrib_emp, spellings, donor_name, entity_cd, clean_cents, gift_count, flagged_count, recipient_count)
  SELECT lower(trim(coalesce(c.ctrib_naml,''))) || '|' || lower(trim(coalesce(c.ctrib_namf,''))), lower(trim(coalesce(c.ctrib_city,''))), lower(trim(coalesce(c.ctrib_emp,''))),
         max(c.ctrib_naml), max(c.ctrib_namf), max(c.ctrib_city), max(c.ctrib_emp),
         count(DISTINCT coalesce(c.ctrib_naml,'') || '|' || coalesce(c.ctrib_namf,'') || '|' || coalesce(c.ctrib_city,'') || '|' || coalesce(c.ctrib_emp,'')),
         trim(coalesce(max(c.ctrib_namf), '') || ' ' || coalesce(max(c.ctrib_naml), '')), max(c.entity_cd),
         coalesce(sum(CASE WHEN c.unmatched_496_in_period = 0 AND c.possible_duplicate_496 = 0 THEN c.amount_cents END), 0),
         sum(c.unmatched_496_in_period = 0 AND c.possible_duplicate_496 = 0),
         sum(c.unmatched_496_in_period = 1 OR c.possible_duplicate_496 = 1),
         count(DISTINCT f.filer_id)
  FROM contributions c LEFT JOIN filings f ON f.filing_id = c.filing_id
  GROUP BY 1, 2, 3;
INSERT INTO donor_group_members (contribution_id, donor_group_id)
  SELECT c.id, g.id FROM contributions c JOIN donor_groups g
    ON g.name_key = lower(trim(coalesce(c.ctrib_naml,''))) || '|' || lower(trim(coalesce(c.ctrib_namf,'')))
   AND g.city_key = lower(trim(coalesce(c.ctrib_city,''))) AND g.emp_key = lower(trim(coalesce(c.ctrib_emp,'')));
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
         CASE WHEN coalesce(lower(trim(ctrib_emp)), '') IN ('', 'none', 'n/a', 'na', 'n.a.', 'retired', 'not employed', 'unemployed', 'not applicable', 'homemaker', 'self', 'self employed', 'self-employed', 'candidate', 'owner') OR lower(trim(coalesce(ctrib_emp,''))) LIKE 'self %' OR lower(trim(coalesce(ctrib_emp,''))) LIKE 'self-%' THEN 1 ELSE 0 END,
         sum(amount_cents), count(*), count(DISTINCT ctrib_naml)
  FROM contributions GROUP BY 1;
