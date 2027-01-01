-- Ballot measures (docs/rules.md "Ballot measures"). One row per distinct
-- (committee, measure number, name, place, election, source) link. Never a
-- total per measure or per side: one committee can work on several
-- measures and money moves between committees.
DROP TABLE IF EXISTS ballot_measure_links;
DROP TABLE IF EXISTS measures;
CREATE TABLE ballot_measure_links (
  id            INTEGER PRIMARY KEY,
  filer_id      TEXT NOT NULL,      -- the committee (xref-resolved)
  bal_num       TEXT,               -- as written, trimmed
  bal_name      TEXT,               -- as written, trimmed
  bal_juris     TEXT,               -- as written, trimmed
  sup_opp       TEXT,               -- 'S', 'O' or NULL
  elect_date    TEXT,               -- cover page ELECT_DATE, ISO, or NULL
  latest_rpt    TEXT,
  filings_n     INTEGER NOT NULL,
  source        TEXT NOT NULL,      -- 'cover' (BAL_NUM), 'cover name' (number read from BAL_NAME), 'committee name' (number read from the committee's own name; no cover link)
  number        TEXT,               -- the measure number/letter used for grouping, or NULL
  place_key     TEXT,               -- 'STATEWIDE' for the statewide synonyms, else upper space-folded bal_juris
  group_key     TEXT,               -- 'P|33' for a statewide prop this cycle; 'M|num|place|election' for a local measure; NULL -> "Other measures"
  hard_to_decide TEXT
);
-- One row per grouped measure. Titles for statewide props come from the
-- Secretary of State's archived voter guide (official_titles.csv), never
-- written by hand.
CREATE TABLE measures (
  group_key     TEXT PRIMARY KEY,
  kind          TEXT NOT NULL,      -- 'prop' (statewide) or 'measure' (local)
  number        TEXT NOT NULL,
  place         TEXT NOT NULL,      -- 'Statewide' or the place as most commonly written
  election      TEXT,               -- ISO date or NULL
  official_title TEXT,              -- statewide only
  guide_url     TEXT,               -- statewide only
  support_n     INTEGER NOT NULL,
  oppose_n      INTEGER NOT NULL,
  unstated_n    INTEGER NOT NULL,
  largest_committee_cents INTEGER NOT NULL DEFAULT 0  -- biggest single committee's clean gifts, for ranking only; never a side total
);
