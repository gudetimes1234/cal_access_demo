-- Built from sq.contributions itself (already classified), so the counting
-- rules are the gift pipeline's by construction. Clean = not flagged.
CREATE OR REPLACE TEMP TABLE cc AS
  SELECT id, filing_id, ctrib_naml, ctrib_namf, ctrib_city, ctrib_st, ctrib_emp, entity_cd, amount_cents,
         (unmatched_496_in_period = 0 AND possible_duplicate_496 = 0) AS clean
  FROM sq.contributions;

CREATE OR REPLACE TEMP TABLE cf AS
  SELECT c.*, f.filer_id FROM cc c LEFT JOIN sq.filings f ON f.filing_id = c.filing_id;

INSERT INTO sq.donor_groups (ctrib_naml, ctrib_namf, ctrib_city, ctrib_emp, donor_name, entity_cd,
                             clean_cents, gift_count, flagged_count, recipient_count)
  SELECT ctrib_naml, ctrib_namf, ctrib_city, ctrib_emp,
         trim(coalesce(ctrib_namf, '') || ' ' || coalesce(ctrib_naml, '')),
         mode(entity_cd),
         coalesce(sum(CASE WHEN clean THEN amount_cents END), 0),
         count(*) FILTER (WHERE clean),
         count(*) FILTER (WHERE NOT clean),
         count(DISTINCT filer_id) FILTER (WHERE clean)
  FROM cf
  GROUP BY ctrib_naml, ctrib_namf, ctrib_city, ctrib_emp
  ORDER BY 7 DESC, 5;

INSERT INTO sq.committee_totals (filer_id, name, clean_cents, gift_count, flagged_count, donor_count, latest_rpt)
  SELECT f.filer_id,
         arg_max(f.filer_naml, f.rpt_date),
         coalesce(sum(CASE WHEN c.clean THEN c.amount_cents END), 0),
         count(c.id) FILTER (WHERE c.clean),
         count(c.id) FILTER (WHERE NOT c.clean),
         count(DISTINCT (c.ctrib_naml, c.ctrib_namf, c.ctrib_city, c.ctrib_emp)) FILTER (WHERE c.clean),
         max(f.rpt_date)
  FROM sq.filings f LEFT JOIN cc c ON c.filing_id = f.filing_id
  GROUP BY f.filer_id
  ORDER BY 3 DESC;

INSERT INTO sq.city_totals (city, display_city, state, clean_cents, gift_count, donor_count)
  SELECT lower(trim(ctrib_city)), mode(trim(ctrib_city)), mode(ctrib_st),
         sum(amount_cents), count(*), count(DISTINCT (ctrib_naml, ctrib_namf, ctrib_emp))
  FROM cc WHERE clean AND nullif(trim(ctrib_city), '') IS NOT NULL
  GROUP BY 1 ORDER BY 4 DESC;

INSERT INTO sq.employer_totals (employer, display_employer, is_placeholder, clean_cents, gift_count, donor_count)
  SELECT coalesce(lower(trim(ctrib_emp)), ''), coalesce(mode(trim(ctrib_emp)), '(blank)'),
         CASE WHEN coalesce(lower(trim(ctrib_emp)), '') IN ('', 'none', 'n/a', 'na', 'n.a.', 'retired', 'not employed', 'unemployed', 'not applicable', 'homemaker')
              THEN 1 ELSE 0 END,
         sum(amount_cents), count(*), count(DISTINCT (ctrib_naml, ctrib_namf, ctrib_city))
  FROM cc WHERE clean
  GROUP BY 1 ORDER BY 4 DESC;
