# Give the site direction: match how Cal-Access works

Feature parity comes first. Copy the old site's structure, not its colors, logos or artwork.

## 1. One layout for every page
```
+------------------+------------------------------------------+
| Search     [Go]  | Campaign finance > Committees            |
| Advanced search  | LEE FOR STATE ASSEMBLY 2026              |
|                  | Alex Lee, Assembly District 24           |
| Home             |                                          |
| CAMPAIGN FINANCE | Cycle: [2025-2026] [2023-2024]           |
|  Candidates      | View:  Overview | Received | Made |      |
|  Ballot measures |        Spending | Late | Filings         |
|  Committees      |                                          |
|  Donors          | What this page shows, in one sentence    |
|  Late filings    | Type: All | Money | Goods | Loans        |
| LOBBYING         | [Download CSV]                           |
|  Lobbyists       |                                          |
|  Firms           | Table, with sortable columns             |
|  Employers       |                                          |
| HELP             |                                          |
|  How to use this |                                          |
|  Status          |                                          |
+------------------+------------------------------------------+
```
- The left menu never moves or changes. Highlight the current page. Remove the top row of links.
- On phones, it becomes a menu button with the same items in the same order.
- Use the full width for tables. There's a lot of empty space on wide screens.

## 2. Home page
- Start with a hero: "Who funds California politics?", one sentence on what the site does, a large search box covering donors, committees and candidates, and four buttons: Look up a politician, Follow a ballot measure, See the biggest donors, Surprise me.
- Show the years covered and real gift counts.
- Keep all the home page data that's there now, below the hero.

## 3. Committee and candidate pages
- Replace the long scroll with the views above, one at a time. Each has its own address.
- Explain every page in one plain sentence at the top.
- Tables show contributor, type, city, state, committee ID, employer, occupation, amount, gift date, filed date and transaction number. Leave out ZIP codes.
- Every column sorts. If a contributor is a committee, link to it.

## 4. Missing features
1. Loans received, with their own amendment check and counting rule
2. Contribution type filter
3. CSV download of whatever is on screen, with its filters
4. "How to use this": how to look someone up, what each view means, and where the data comes from

## 5. Add the 2025-2026 cycle
- Use the same rules and checks, and report the match rate for each cycle separately.
- Add the cycle picker to every page. Show only cycles we've loaded, newest first.
- Never mix cycles in one total.
- If the file would pass 2 GB or the cost goes up, stop and tell me.

## Order
Build the layout, the home page and one committee page first. Deploy, send me screenshots, and keep going unless I stop you. Then do the rest in order, deploying after each part.

## Never
- Never remove data that's on a page now. Move it into a view.
- Never change the 2023-2024 totals.
- Never make a page look different from the others to fit more in.
- Never show a button for something that isn't built.

## Example
- Good: I open any page and know in 5 seconds what it is, which years it covers and what I can click.
- Bad: a name, a long list, and gray text at the bottom explaining it.
- Why: most visitors arrive from a shared link, not the home page.

## Done when
For every feature on the old committee page, docs/parity.md says "matched", or why not. Show me our page beside the old one. Then update the gallery.
