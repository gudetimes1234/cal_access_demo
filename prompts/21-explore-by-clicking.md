# Make the site something you can explore by clicking

Do this right after the part you're on, before lobbying.

## User
Someone curious who doesn't know any names. They want to click around and find something interesting.

## Current behavior
Donors, Candidates and Search open to an empty box. If you don't know a name, you're stuck.

## Desired outcome
From the home page, I can reach an interesting donor, committee or candidate in two clicks without typing, and every page leads to more.

## Home page
Keep the search box at the top, then show:
1. **Biggest donors**, top 10, with "see all"
2. **Committees that received the most**, top 10, with "see all"
3. **Biggest single gifts**, top 10
4. **Ballot measures**, as a list to click
5. **Browse by:** office, party, city, employer
6. **Surprise me:** opens a random committee that has gifts

## Every list page
- Shows results right away, with no typing. Sort by amount, name or date, and filter where it makes sense.
- **Candidates:** pick an office, then a district, then a person.
- **Cities and employers:** list them by total given. Clicking one shows its gifts.

## Every name is a link
- Give each donor their own page: what they gave, grouped by who got it, largest first.
- Donor, committee, candidate, city, employer and measure names link everywhere they appear.
- The address changes with each filter, so I can share a page and the back button works.

## Fix "frank"
I searched "frank" and got nothing, but it worked later. Test right after the machine wakes up, during a deploy, and while typing fast. Find the cause. Until results arrive, show "Searching…". If it fails, say so and offer "Try again". Only say "No donors found" when the search really finished and found none.

## Constraints
- Build these lists ahead of time in DuckDB, so each page loads in under 1 second on the live site.
- Use the same counting rules. Flagged gifts stay out of totals.
- Label them "itemized gifts we loaded, 2023-2024". It isn't everything a committee raised.
- Group donors by exact name, city and employer, as now. Say that one donor may appear more than once under different spellings.
- Show blank, "None", "N/A" and "Retired" separately from real employers.
- Money passed between committees can be counted more than once. Say so on the biggest lists.
- Add every new page, filter and sort to the screenshot gallery.

## Never
- Never open a page to an empty box.
- Never merge similar names to make a list look cleaner.
- Never describe anyone as suspicious, influential or corrupt. Show the numbers.
- Never send "Surprise me" to a private person.
- Never let bots crawl the filtered pages.

## Example
- Good: home → DaVita → the committee it gave $6M to → that committee's other donors → a city → everyone who gave from there.
- Bad: home → DaVita → a list of gifts with nothing to click but PDFs.
- Why: people find stories by following links, not by reading one list.

## Done when
On the live site, without typing, you can follow that trail. Show me a screenshot of each step, and the load times.
