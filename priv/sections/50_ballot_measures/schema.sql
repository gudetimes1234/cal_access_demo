-- Ballot measures (docs/rules.md "Ballot measures"): what each committee
-- wrote on its Form 460 cover page about the measure it is primarily
-- formed for or against. One row per distinct (committee, measure number,
-- measure name, place, election) as written. Never a total per measure:
-- one committee can work on several, and adding them would count money
-- twice.
CREATE TABLE ballot_measure_links (
  id            INTEGER PRIMARY KEY,
  filer_id      TEXT NOT NULL,      -- the committee (xref-resolved)
  bal_num       TEXT,               -- as written, trimmed
  bal_name      TEXT,               -- as written, trimmed
  bal_juris     TEXT,               -- as written, trimmed
  sup_opp       TEXT,               -- 'S', 'O' or NULL as written
  elect_date    TEXT,               -- cover page ELECT_DATE, ISO, or NULL
  latest_rpt    TEXT,               -- newest report date that carried this exact link
  filings_n     INTEGER NOT NULL,   -- how many of the committee's filings said this
  -- Grouping key, NULL unless number, place and election are all clear:
  -- number = 1-3 letters or digits after trimming; place = case-folded
  -- text; election present. Everything else goes under "Other measures".
  group_key     TEXT,
  hard_to_decide TEXT               -- why a human should look (NULL if not)
);
