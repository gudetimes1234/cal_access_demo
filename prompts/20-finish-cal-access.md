# Finish Cal-Access: date rule, ballot measures, search, lobbying

Save this prompt in my prompts folder as 20-finish-cal-access.md, then start. Read docs/rules.md, docs/parity.md and docs/progress.md first. Work in this order. Commit, deploy and update /status after each part. If you run low on room, write where you are in docs/progress.md and stop cleanly.

## 1. Push
Scan the 4 unpushed commits for secrets and personal details, then push main. From now on, push after each part that passes.

## 2. Date rule for gifts (approved)
Decide filing by filing:
- Valid period, fully inside 2023-2024: keep all its gifts, whatever their dates.
- Valid period, fully outside: skip all its gifts.
- Broken, blank or crossing the edge: decide by each gift's own date, as now.

"Valid" means it starts before it ends, lasts a year or less, and doesn't end after the filing was submitted. If many good filings fail that, show me first. Show odd dates as filed, with "may be a typo". Never correct them.

Deploy it if all four checks pass:
1. Gift match rate before and after, by percent of filings and by dollars. It's 99.63% now.
2. No filing that matched before stops matching.
3. Filing 2894784 reaches $7,000.00, and 2707687 adds nothing. If the missing $1,500 wasn't a date problem, say what it was.
4. List how many gifts were added and removed, with the 20 largest.

Then record the new count and total as the numbers that must not change. If a check fails, stop on this part only.

## 3. Ballot measures (approved)
- Group by measure number or letter, plus election and place. Proposition numbers get reused, so never group by number alone.
- Only group when those clearly match. List everything else exactly as written, under "Other measures".
- Show each committee, whether it supports or opposes, and a link to its page.
- Never show a total per measure. One committee can work on several, so adding them up would count money twice.
- Show me 20 groupings that were hard to decide.

## 4. Advanced search
Search gifts by donor, employer, city, amount, date and recipient. Use the same counting rules, show the 50 largest matches, and keep it under 1 second on the live site.

## 5. Lobbying
Lobbyists, firms, employers, and who paid whom. Check how amendments work in each table and write the rule in docs/rules.md before building. Have a separate agent work out the same numbers its own way.

## For every part
- Compare with the state's reported totals wherever they exist, and report the match rate.
- Add real-row tests, and add the new pages to the gallery.
- Label new sections "not yet checked against official filings".

## Never
- Never change a rule to improve a match rate.
- Never merge names or measures because they look similar.
- Never load addresses, phone numbers or emails.
- Never show zero when the truth is "we don't have this".
- Never run two data builds at once.
- Never merge the screenshot-gallery branch.
- Never touch vindor-site.

## Example
- Input: one committee wrote "Prop 1", another wrote "Yes on 1, housing bonds", and a third wrote "Measure 1, City of Ukiah".
- Good: group the first two only if the election also matches. Keep Ukiah separate.
- Bad: put all three under "Proposition 1".
- Why: the same number can mean a state law or a local one. Mixing them credits money to the wrong fight.

## Final report
What shipped, every match rate, what you didn't do and why, and 3 numbers per new section for me to check, with PDF pages you've confirmed.
