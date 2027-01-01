-- Shared DuckDB macros, identical to the ones 02_classify.sql defines
-- (CREATE OR REPLACE, so loading both is harmless). Section load scripts
-- (priv/sections/*/load.sql) can rely on these whether they run after the
-- full classify or on their own via `mix calaccess.build_section`.

CREATE OR REPLACE MACRO calaccess_parse_date(s) AS (
  CASE WHEN regexp_matches(trim(s), '^\d{1,2}/\d{1,2}/\d{4}(\s|$)')
    THEN try_strptime(regexp_extract(trim(s), '^(\d{1,2}/\d{1,2}/\d{4})', 1), '%-m/%-d/%Y')::DATE
  END
);

CREATE OR REPLACE MACRO calaccess_parse_amount(s) AS (
  CASE WHEN regexp_matches(trim(s), '^-?(\d+\.?\d*|\.\d+)$')
    THEN try_cast(trim(s) AS DECIMAL(18, 2))
  END
);
