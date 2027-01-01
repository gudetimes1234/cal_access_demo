-- Explore lists (prompts/21-explore-by-clicking.md, docs/rules.md "Explore
-- lists"). Everything here is "itemized gifts we loaded, 2023-2024", clean
-- gifts only (flagged Form 496 gifts are in no total), grouped exactly as
-- donor search groups: (last name, first name, city, employer) as written.
-- One donor can appear more than once under different spellings; money
-- passed between committees can be counted more than once.
CREATE TABLE donor_groups (
  id            INTEGER PRIMARY KEY,
  ctrib_naml    TEXT,
  ctrib_namf    TEXT,
  ctrib_city    TEXT,
  ctrib_emp     TEXT,
  donor_name    TEXT NOT NULL,      -- "FIRST LAST" as donor search shows it
  entity_cd     TEXT,               -- most common code on the group's gifts (IND, OTH, COM, ...)
  clean_cents   INTEGER NOT NULL,   -- sum of clean gifts
  gift_count    INTEGER NOT NULL,   -- clean gifts
  flagged_count INTEGER NOT NULL,   -- flagged Form 496 gifts, shown, never summed
  recipient_count INTEGER NOT NULL  -- distinct committees given to
);
CREATE TABLE committee_totals (
  filer_id      TEXT PRIMARY KEY,
  name          TEXT NOT NULL,      -- cover-page name on the committee's latest loaded filing
  clean_cents   INTEGER NOT NULL,
  gift_count    INTEGER NOT NULL,
  flagged_count INTEGER NOT NULL,
  donor_count   INTEGER NOT NULL,   -- distinct donor groups
  latest_rpt    TEXT
);
CREATE TABLE city_totals (
  city          TEXT PRIMARY KEY,   -- as written, case-folded for grouping (display = most common spelling)
  display_city  TEXT NOT NULL,
  state         TEXT,               -- most common state on the rows
  clean_cents   INTEGER NOT NULL,
  gift_count    INTEGER NOT NULL,
  donor_count   INTEGER NOT NULL
);
CREATE TABLE employer_totals (
  employer      TEXT PRIMARY KEY,   -- case-folded key
  display_employer TEXT NOT NULL,
  is_placeholder INTEGER NOT NULL,  -- 1 for blank, None, N/A, Retired and the like: not a real employer
  clean_cents   INTEGER NOT NULL,
  gift_count    INTEGER NOT NULL,
  donor_count   INTEGER NOT NULL
);
