Yes, make the epic and build step 1, with these changes:

1. **Full names:** "Frank Nelson", "Nelson Frank" and "nelson" must all find Frank Nelson. Every word typed must match somewhere in the first or last name.
2. **Active run only:** never mix gifts from older runs.
3. **Same name:** group by name, city and employer. Label shared names "same name, may be different people".
4. **Uncertain gifts:** show both kinds of flagged Form 496 gifts with their labels, outside the subtotal.
5. **Broad searches:** require 3 characters, cap the results, and say when there are more.
6. **PDF link:** use each gift's own filing_id and amend_id.
7. **Total check:** tell me whether $1,634,253,739.17 includes flagged gifts. If so, give me the total without them.

## Never
- Never call the numbers "proven" until I've checked three gifts against the PDFs.
- Never show a subtotal that includes flagged gifts.
- Never add charts, filters, styling work or other pages.

## Example
- Input: I search "frank nelson".
- Good: Frank Nelson, $250, 2023-06-12, the recipient's name, and a link to filing 2827541, amendment 1.
- Bad: no results, because no single column contains "frank nelson".
- Why: people type full names. An empty page looks like the donor doesn't exist.

## Done when
I can search "frank nelson", see that gift, and open its PDF. Show me a screenshot and the search time.
