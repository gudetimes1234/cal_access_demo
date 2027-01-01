-- Rule (docs/rules.md, "Filers"): FILERNAME_CD holds every name a filer has
-- ever had, one row per change. The current name is the row with the
-- newest EFFECT_DT; ties broken by taking the longest NAML (the more
-- complete spelling). FILER_TYPE comes from that same row. One filer_id
-- (of 350,753) has two FILER_TYPEs across its rows; the newest row wins.
INSERT INTO sq.filers (filer_id, filer_type, status, naml, namf, namt, nams, display_name, effect_dt, name_rows)
SELECT filer_id, filer_type, status, naml, namf, namt, nams,
       trim(coalesce(namf, '') || ' ' || coalesce(naml, '')) AS display_name,
       strftime(effect_dt, '%Y-%m-%d'), name_rows
FROM (
  SELECT trim(FILER_ID) AS filer_id, trim(FILER_TYPE) AS filer_type, trim(STATUS) AS status,
         nullif(trim(NAML), '') AS naml, nullif(trim(NAMF), '') AS namf,
         nullif(trim(NAMT), '') AS namt, nullif(trim(NAMS), '') AS nams,
         calaccess_parse_date(EFFECT_DT) AS effect_dt,
         count(*) OVER (PARTITION BY trim(FILER_ID)) AS name_rows,
         row_number() OVER (PARTITION BY trim(FILER_ID)
                            ORDER BY calaccess_parse_date(EFFECT_DT) DESC NULLS LAST,
                                     length(coalesce(NAML, '')) DESC) AS rn
  FROM read_parquet(getvariable('parquet_dir') || '/filername_cd.parquet')
  WHERE trim(FILER_ID) <> '' AND FILER_ID IS NOT NULL
    -- Decision (docs/decisions.md #1): treasurers/responsible officers are
    -- private individuals named on someone else's filing, and 'PAYMENT TO
    -- INFLUENCE' rows are not filers a visitor looks up. Left out.
    AND trim(FILER_TYPE) NOT IN ('TREASURER/RESPONSIBLE OFFICER', 'PAYMENT TO INFLUENCE')
)
WHERE rn = 1 AND coalesce(naml, '') <> ''
ORDER BY filer_id;

INSERT INTO sq.filer_xrefs (xref_id, filer_id)
SELECT trim(XREF_ID), trim(FILER_ID)
FROM read_parquet(getvariable('parquet_dir') || '/filer_xref_cd.parquet')
WHERE trim(XREF_ID) <> '' AND trim(FILER_ID) <> '' AND trim(XREF_ID) <> trim(FILER_ID)
ORDER BY 1;
