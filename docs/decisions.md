# Decisions made without asking

Ordered newest first. Each one picked the safer option: show less, never
guess a number, never spend money. Reverse any of them by saying so.

1. **The "Late filings" block on a committee page is a `Phoenix.LiveComponent`,
   not a plain function component**, so it can page itself (ActBlue
   California alone has 4,882 late contribution rows -- one static page
   would have hidden nearly all of them). `AGENTS.md` says to avoid
   `LiveComponent`s absent a strong reason; the reason here is the
   section brief's own constraint -- the block must live in its own
   module with exactly one line added to `CommitteeLive`'s template
   (money-out and filing-history are editing that same file concurrently)
   -- and only a `LiveComponent` can hold its own `handle_event` for
   paging without adding clauses to `CommitteeLive` itself.
2. **Treasurers and "payment to influence" rows are not loaded into `filers`.**
   FILERNAME_CD has 155,569 TREASURER/RESPONSIBLE OFFICER rows -- private
   individuals named on someone else's filing, not anyone a visitor looks up --
   and 2,797 PAYMENT TO INFLUENCE rows. Leaving them out cut `filers` from
   350,746 to 193,910 rows (and the file by 30 MB). Reversible in one line of
   `priv/sections/00_filers/load.sql`.
2. **Committee URLs keep the id that appears in the filing data** (the
   `FILER_ID` on the cover page), even when it is a legacy XREF id, because
   that is the id every gift row already carries. Names are resolved through
   `filer_xrefs` to the canonical record. 176 of 20,802 cover-page filer ids
   (0.8%) resolve to neither and keep the cover-page name.
3. **Dates stay ISO (`2024-09-13`)** everywhere rather than the state site's
   `9/13/2024`; one format, sortable, no locale guessing.
