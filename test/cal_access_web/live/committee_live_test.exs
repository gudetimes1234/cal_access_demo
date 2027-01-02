defmodule CalAccessWeb.CommitteeLiveTest do
  use CalAccessWeb.ConnCase, async: true

  import Phoenix.LiveViewTest

  test "search result links to the committee page, which shows the reported total", %{conn: conn} do
    {:ok, view, _} = live(conn, ~p"/")
    render_change(view, "search", %{"q" => "frank nelson"})
    html = render_async(view)
    assert html =~ ~p"/committees/1457476"

    {:ok, overview, _} = live(conn, ~p"/committees/1457476")
    assert has_element?(overview, "#committee-name", "CASTILLO FOR ASSEMBLY 2024")

    {:ok, received, _} = live(conn, ~p"/committees/1457476/received")
    assert has_element?(received, "#committee-gift-list a[href*='filingid=2827541&amendid=1']")
    # Contributor ID as filed: linked when the state's registry knows it,
    # plain text when it doesn't (fixture rows in priv/sections/05_contributor_ids).
    assert has_element?(received, "#committee-gift-list a[href='/committees/1457476']", "1457476")

    assert has_element?(
             received,
             "#committee-gift-list span[title*='Not a filer ID']",
             "C00401224"
           )

    {:ok, filings, _} = live(conn, ~p"/committees/1457476/filings")
    assert has_element?(filings, "#committee-filings", "10,492.91")
    assert has_element?(filings, "#committee-filing-history", "35")
    assert has_element?(filings, "#committee-filing-history a[href*='/filings/1457476']")
    assert has_element?(filings, "#committee-filings", "3,766.65")

    {:ok, spending, _} = live(conn, ~p"/committees/1457476/spending")
    assert has_element?(spending, "#committee-spending", "1,762.95")

    assert has_element?(
             spending,
             "#committee-spending-list a[href*='filingid=2827541&amendid=1']"
           )

    {:ok, given, _} = live(conn, ~p"/committees/1457476/given")
    assert has_element?(given, "#committee-contributions-made", "No contributions made")
  end

  test "unknown filer renders not-found text, not a crash", %{conn: conn} do
    {:ok, page, _} = live(conn, ~p"/committees/0")
    assert has_element?(page, "#committee-page", "No committee found")
  end
end
