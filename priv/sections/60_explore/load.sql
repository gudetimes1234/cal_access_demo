-- Built from sq.contributions itself (already classified), so the counting
-- rules are the gift pipeline's by construction. Clean = not flagged.
CREATE OR REPLACE MACRO ex_fold(x) AS lower(trim(regexp_replace(coalesce(x, ''), '\s+', ' ', 'g')));
-- Placeholder employers: not a business. Anything starting with "self",
-- and the exact answers listed. Compared on the folded key.
CREATE OR REPLACE MACRO ex_placeholder(k) AS
  (k = '' OR regexp_matches(k, '^(myself$|self(\b|employed|-)|candidate$|owner$|same$|none(\b|retired)|n/?a$|n/a\b|n\.a\.?$|retired\b|not employed|unemployed|not applicable|not provided|homemaker$|unknown\b|info(rmation)? requested|requested$|declined$|[-.]+$)'));

CREATE OR REPLACE TEMP TABLE cc AS
  SELECT id, filing_id, ctrib_naml, ctrib_namf, ctrib_city, ctrib_st, ctrib_emp, entity_cd, amount_cents,
         (unmatched_496_in_period = 0 AND possible_duplicate_496 = 0) AS clean,
         ex_fold(ctrib_naml) || '|' || ex_fold(ctrib_namf) AS name_key,
         ex_fold(ctrib_city) AS city_key,
         ex_fold(ctrib_emp) AS emp_key
  FROM sq.contributions;

CREATE OR REPLACE TEMP TABLE cf AS
  SELECT c.*, f.filer_id FROM cc c LEFT JOIN sq.filings f ON f.filing_id = c.filing_id;

CREATE OR REPLACE TEMP TABLE groups AS
  SELECT name_key, city_key, emp_key,
         mode(ctrib_naml) AS ctrib_naml, mode(ctrib_namf) AS ctrib_namf,
         mode(ctrib_city) AS ctrib_city, mode(ctrib_emp) AS ctrib_emp,
         count(DISTINCT (coalesce(ctrib_naml, ''), coalesce(ctrib_namf, ''), coalesce(ctrib_city, ''), coalesce(ctrib_emp, ''))) AS spellings,
         mode(entity_cd) AS entity_cd,
         coalesce(sum(CASE WHEN clean THEN amount_cents END), 0) AS clean_cents,
         count(*) FILTER (WHERE clean) AS gift_count,
         count(*) FILTER (WHERE NOT clean) AS flagged_count,
         count(DISTINCT filer_id) FILTER (WHERE clean) AS recipient_count
  FROM cf
  GROUP BY name_key, city_key, emp_key;

INSERT INTO sq.donor_groups (name_key, city_key, emp_key, ctrib_naml, ctrib_namf, ctrib_city, ctrib_emp, spellings,
                             donor_name, entity_cd, clean_cents, gift_count, flagged_count, recipient_count)
  SELECT name_key, city_key, emp_key, ctrib_naml, ctrib_namf, ctrib_city, ctrib_emp, spellings,
         trim(coalesce(ctrib_namf, '') || ' ' || coalesce(ctrib_naml, '')),
         entity_cd, clean_cents, gift_count, flagged_count, recipient_count
  FROM groups
  ORDER BY clean_cents DESC, name_key, city_key, emp_key;

INSERT INTO sq.donor_group_members (contribution_id, donor_group_id)
  SELECT c.id, g.id
  FROM cc c JOIN sq.donor_groups g ON g.name_key = c.name_key AND g.city_key = c.city_key AND g.emp_key = c.emp_key
  ORDER BY c.id;

INSERT INTO sq.committee_totals (filer_id, name, clean_cents, gift_count, flagged_count, donor_count, latest_rpt)
  SELECT f.filer_id,
         arg_max(f.filer_naml, f.rpt_date),
         coalesce(sum(CASE WHEN c.clean THEN c.amount_cents END), 0),
         count(c.id) FILTER (WHERE c.clean),
         count(c.id) FILTER (WHERE NOT c.clean),
         count(DISTINCT (c.name_key, c.city_key, c.emp_key)) FILTER (WHERE c.clean),
         max(f.rpt_date)
  FROM sq.filings f LEFT JOIN cc c ON c.filing_id = f.filing_id
  GROUP BY f.filer_id
  ORDER BY 3 DESC;

INSERT INTO sq.city_totals (city, display_city, state, clean_cents, gift_count, donor_count)
  SELECT city_key, mode(trim(ctrib_city)), mode(ctrib_st),
         sum(amount_cents), count(*), count(DISTINCT (name_key, emp_key))
  FROM cc WHERE clean AND city_key <> ''
  GROUP BY 1 ORDER BY 4 DESC;

INSERT INTO sq.employer_totals (employer, display_employer, is_placeholder, clean_cents, gift_count, donor_count)
  SELECT emp_key, CASE WHEN emp_key = '' THEN '(blank)' ELSE mode(trim(ctrib_emp)) END,
         CASE WHEN ex_placeholder(emp_key) THEN 1 ELSE 0 END,
         sum(amount_cents), count(*), count(DISTINCT (name_key, city_key))
  FROM cc WHERE clean
  GROUP BY 1 ORDER BY 4 DESC;
