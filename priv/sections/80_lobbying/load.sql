-- Rule (docs/rules.md, "Lobbying"):
--   * Filings: CVR_LOBBY_DISCLOSURE_CD, FORM_TYPE F625 (firm) or F635
--     (employer). Winner = MAX(AMEND_ID) per FILING_ID on the COVER PAGE;
--     payment rows count only at that AMEND_ID (a later cover with no
--     payment rows means everything was withdrawn).
--   * In cycle: the winning cover's FROM_DATE >= from_date AND
--     THRU_DATE <= to_date, both dates valid and in order. Same idea as
--     the approved gift rule: the filing's own period decides. Periods
--     that cross an edge, or are unreadable, are left out and counted in
--     lobby_excluded.
--   * Amount: PER_TOTAL only. CUM_TOTAL is session-to-date and never
--     summed; FEES/REIMB/ADVAN are not summed (they disagree with
--     PER_TOTAL on a few hundred rows and are the wrong side).
--   * MEMO_CODE 'Y' rows are COUNTED: on F625P2 the filing's own summary
--     equals the sum including them on 1,398 of 1,562 filings and
--     excluding them on 31 (docs/rules.md).
--   * Counterparty: EMPLR_NAML on both schedules (EMPLR_ID is blank on
--     F635P3B). Resolved to a filer id only when the folded name equals a
--     folded FILER_NAML used by exactly one in-cycle F625/F635 filer.

CREATE OR REPLACE MACRO lb_fold(x) AS upper(trim(regexp_replace(coalesce(x, ''), '\s+', ' ', 'g')));

CREATE OR REPLACE TEMP TABLE lb_cvr_all AS
  SELECT filing_id, try_cast(amend_id AS INTEGER) AS amend_id, trim(form_type) AS form_type,
         nullif(trim(filer_id), '') AS filer_id, nullif(trim(filer_naml), '') AS filer_naml,
         nullif(trim(entity_cd), '') AS entity_cd,
         calaccess_parse_date(rpt_date) AS rpt_date,
         calaccess_parse_date(from_date) AS from_date,
         calaccess_parse_date(thru_date) AS thru_date
  FROM read_parquet(getvariable('parquet_dir') || '/cvr_lobby_disclosure_cd.parquet')
  WHERE trim(form_type) IN ('F625', 'F635');

CREATE OR REPLACE TEMP TABLE lb_cvr AS
  SELECT c.* FROM lb_cvr_all c
  JOIN (SELECT filing_id, max(amend_id) AS amend_id FROM lb_cvr_all GROUP BY filing_id) w
    ON w.filing_id = c.filing_id AND w.amend_id = c.amend_id
  WHERE c.filer_id IS NOT NULL;

CREATE OR REPLACE TEMP TABLE lb_pay_all AS
  SELECT filing_id, try_cast(amend_id AS INTEGER) AS amend_id, line_item, trim(form_type) AS form_type,
         nullif(trim(emplr_naml), '') AS emplr_naml,
         calaccess_parse_amount(per_total) AS per_total,
         coalesce(trim(memo_code) = 'Y', false) AS memo_y,
         try_cast(per_total AS DOUBLE) IS NULL AND nullif(trim(per_total), '') IS NOT NULL AS bad_amount
  FROM read_parquet(getvariable('parquet_dir') || '/lpay_cd.parquet')
  WHERE trim(form_type) IN ('F625P2', 'F635P3B');

-- Period class per winning cover
CREATE OR REPLACE TEMP TABLE lb_cvr_class AS
  SELECT *,
    CASE
      WHEN from_date IS NULL OR thru_date IS NULL OR from_date > thru_date THEN 'period unreadable'
      WHEN from_date >= getvariable('from_date')::DATE AND thru_date <= getvariable('to_date')::DATE THEN 'in'
      WHEN thru_date < getvariable('from_date')::DATE OR from_date > getvariable('to_date')::DATE THEN 'outside the cycle'
      ELSE 'period crosses a cycle edge'
    END AS period_class
  FROM lb_cvr;

-- Payment rows at the winning amendment, joined to their cover
CREATE OR REPLACE TEMP TABLE lb_rows AS
  SELECT p.filing_id, p.amend_id, p.line_item, p.form_type,
         c.filer_id, c.form_type AS cover_form, c.from_date, c.thru_date, c.rpt_date, c.period_class,
         p.emplr_naml, coalesce(p.per_total, 0) AS per_total, p.memo_y, p.bad_amount
  FROM lb_pay_all p
  JOIN lb_cvr_class c ON c.filing_id = p.filing_id AND c.amend_id = p.amend_id
  WHERE (p.form_type = 'F625P2' AND c.form_type = 'F625') OR (p.form_type = 'F635P3B' AND c.form_type = 'F635');

-- Exclusions (filings counted once, rows and cents from the winning amendment)
INSERT INTO sq.lobby_excluded (reason, filings_n, rows_n, cents)
  SELECT period_class, count(DISTINCT filing_id), count(*), round(sum(per_total) * 100)::BIGINT
  FROM lb_rows WHERE period_class <> 'in' GROUP BY 1
  UNION ALL
  SELECT 'payment rows with no cover page at their amendment', count(DISTINCT p.filing_id), count(*), round(sum(coalesce(p.per_total, 0)) * 100)::BIGINT
  FROM lb_pay_all p
  JOIN (SELECT filing_id, max(amend_id) AS amend_id FROM lb_pay_all GROUP BY filing_id) w ON w.filing_id = p.filing_id AND w.amend_id = p.amend_id
  LEFT JOIN lb_cvr c ON c.filing_id = p.filing_id
  WHERE c.filing_id IS NULL
  UNION ALL
  SELECT 'amount not a number (shifted columns), counted as 0', count(DISTINCT filing_id), count(*), 0
  FROM lb_rows WHERE period_class = 'in' AND bad_amount;

CREATE OR REPLACE TEMP TABLE lb_in AS SELECT * FROM lb_rows WHERE period_class = 'in';

-- Filers: names from the latest in-cycle cover
CREATE OR REPLACE TEMP TABLE lb_names AS
  SELECT filer_id, CASE form_type WHEN 'F625' THEN 'firm' ELSE 'employer' END AS kind,
         arg_max(filer_naml, (rpt_date, thru_date, filing_id)) AS name,
         count(*) AS filings_n, max(rpt_date) AS latest_rpt
  FROM lb_cvr_class WHERE period_class = 'in' AND filer_naml IS NOT NULL
  GROUP BY 1, 2;

-- Name -> filer id, only when unique among in-cycle firm/employer filers
CREATE OR REPLACE TEMP TABLE lb_name_map AS
  SELECT name_key, min(filer_id) AS filer_id
  FROM (SELECT DISTINCT lb_fold(filer_naml) AS name_key, filer_id FROM lb_cvr_class WHERE period_class = 'in' AND filer_naml IS NOT NULL)
  GROUP BY 1 HAVING count(DISTINCT filer_id) = 1;

INSERT INTO sq.lobby_payments (filing_id, amend_id, line_item, side, filer_id, other_name, other_key, other_filer_id,
                               from_date, thru_date, rpt_date, amount_cents, memo_y)
  SELECT r.filing_id, r.amend_id, r.line_item,
         CASE r.form_type WHEN 'F625P2' THEN 'firm' ELSE 'employer' END,
         r.filer_id, r.emplr_naml, lb_fold(r.emplr_naml), m.filer_id,
         r.from_date::TEXT, r.thru_date::TEXT, r.rpt_date::TEXT,
         round(r.per_total * 100)::BIGINT, r.memo_y::INTEGER
  FROM lb_in r LEFT JOIN lb_name_map m ON m.name_key = lb_fold(r.emplr_naml)
  ORDER BY r.filing_id, r.amend_id, r.form_type, try_cast(r.line_item AS INTEGER), r.line_item;

INSERT INTO sq.lobby_filings (filing_id, amend_id, form_type, filer_id, from_date, thru_date, rpt_date, rows_n, total_cents, summary_cents)
  SELECT c.filing_id, c.amend_id, c.form_type, c.filer_id, c.from_date::TEXT, c.thru_date::TEXT, c.rpt_date::TEXT,
         count(r.filing_id), coalesce(round(sum(r.per_total) * 100), 0)::BIGINT,
         (SELECT round(max(calaccess_parse_amount(s.amount_a)) * 100)::BIGINT
            FROM read_parquet(getvariable('parquet_dir') || '/smry_cd.parquet') s
           WHERE s.filing_id = c.filing_id AND try_cast(s.amend_id AS INTEGER) = c.amend_id
             AND trim(s.form_type) = CASE c.form_type WHEN 'F625' THEN 'F625P2' ELSE 'F635P3B' END
             AND trim(s.line_item) = '0')
  FROM lb_cvr_class c LEFT JOIN lb_in r ON r.filing_id = c.filing_id
  WHERE c.period_class = 'in'
  GROUP BY c.filing_id, c.amend_id, c.form_type, c.filer_id, c.from_date, c.thru_date, c.rpt_date;

-- Pair statements per period, then per pair
CREATE OR REPLACE TEMP TABLE lb_firm_side AS
  SELECT filer_id AS firm_filer_id, lb_fold(emplr_naml) AS employer_key, from_date, thru_date,
         round(sum(per_total) * 100)::BIGINT AS cents, arg_max(emplr_naml, per_total) AS employer_name
  FROM lb_in WHERE form_type = 'F625P2' GROUP BY 1, 2, 3, 4;
CREATE OR REPLACE TEMP TABLE lb_emp_side AS
  SELECT filer_id AS employer_filer_id, lb_fold(emplr_naml) AS firm_key, from_date, thru_date,
         round(sum(per_total) * 100)::BIGINT AS cents, arg_max(emplr_naml, per_total) AS firm_name
  FROM lb_in WHERE form_type = 'F635P3B' GROUP BY 1, 2, 3, 4;

-- Resolve each side to (firm_key, employer_key): 'ID:<filer id>' when the
-- name resolves to exactly one filer, else 'N:<folded name>'. So a pair
-- matches across the two sides even when they spell the name differently,
-- but only through a name one of them used on its own cover page.
CREATE OR REPLACE TEMP TABLE lb_firm_keyed AS
  SELECT 'ID:' || f.firm_filer_id AS firm_key, f.firm_filer_id,
         coalesce('ID:' || m.filer_id, 'N:' || f.employer_key) AS employer_key, m.filer_id AS employer_filer_id,
         f.from_date, f.thru_date, f.cents, f.employer_name, n.name AS firm_name
  FROM lb_firm_side f JOIN lb_names n ON n.filer_id = f.firm_filer_id AND n.kind = 'firm'
  LEFT JOIN lb_name_map m ON m.name_key = f.employer_key;
CREATE OR REPLACE TEMP TABLE lb_emp_keyed AS
  SELECT coalesce('ID:' || m.filer_id, 'N:' || e.firm_key) AS firm_key, m.filer_id AS firm_filer_id,
         'ID:' || e.employer_filer_id AS employer_key, e.employer_filer_id,
         e.from_date, e.thru_date, e.cents, n.name AS employer_name, e.firm_name
  FROM lb_emp_side e JOIN lb_names n ON n.filer_id = e.employer_filer_id AND n.kind = 'employer'
  LEFT JOIN lb_name_map m ON m.name_key = e.firm_key;

CREATE OR REPLACE TEMP TABLE lb_periods AS
  SELECT coalesce(f.firm_key, e.firm_key) AS firm_key, coalesce(f.employer_key, e.employer_key) AS employer_key,
         coalesce(f.firm_filer_id, e.firm_filer_id) AS firm_filer_id,
         coalesce(f.employer_filer_id, e.employer_filer_id) AS employer_filer_id,
         coalesce(f.firm_name, e.firm_name) AS firm_name, coalesce(e.employer_name, f.employer_name) AS employer_name,
         coalesce(f.from_date, e.from_date) AS from_date, coalesce(f.thru_date, e.thru_date) AS thru_date,
         f.cents AS firm_cents, e.cents AS emp_cents
  FROM lb_firm_keyed f
  FULL OUTER JOIN lb_emp_keyed e
    ON e.firm_key = f.firm_key AND e.employer_key = f.employer_key AND e.from_date = f.from_date AND e.thru_date = f.thru_date;

INSERT INTO sq.lobby_pairs (firm_filer_id, firm_name, firm_key, employer_filer_id, employer_name, employer_key,
                            firm_side_cents, employer_side_cents, periods_n, agree_n)
  SELECT any_value(firm_filer_id), any_value(firm_name), firm_key, any_value(employer_filer_id), any_value(employer_name), employer_key,
         sum(firm_cents), sum(emp_cents), count(*), count(*) FILTER (WHERE firm_cents = emp_cents)
  FROM lb_periods GROUP BY firm_key, employer_key
  ORDER BY greatest(coalesce(sum(firm_cents), 0), coalesce(sum(emp_cents), 0)) DESC;

INSERT INTO sq.lobby_filers (filer_id, kind, name, name_key, total_cents, other_side_cents, counterparties, filings_n, latest_rpt)
  SELECT n.filer_id, n.kind, n.name, lb_fold(n.name),
         coalesce((SELECT round(sum(per_total) * 100) FROM lb_in r WHERE r.filer_id = n.filer_id
                    AND r.form_type = CASE n.kind WHEN 'firm' THEN 'F625P2' ELSE 'F635P3B' END), 0)::BIGINT,
         (SELECT sum(CASE n.kind WHEN 'firm' THEN p.employer_side_cents ELSE p.firm_side_cents END)
            FROM sq.lobby_pairs p WHERE CASE n.kind WHEN 'firm' THEN p.firm_filer_id ELSE p.employer_filer_id END = n.filer_id),
         (SELECT count(DISTINCT lb_fold(emplr_naml)) FROM lb_in r WHERE r.filer_id = n.filer_id
            AND r.form_type = CASE n.kind WHEN 'firm' THEN 'F625P2' ELSE 'F635P3B' END),
         n.filings_n, n.latest_rpt::TEXT
  FROM lb_names n;
