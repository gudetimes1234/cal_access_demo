defmodule CalAccessWeb.CommitteeLiveTest do
  use CalAccessWeb.ConnCase, async: true

  import Phoenix.LiveViewTest

  test "search result links to the committee page, which shows the reported total", %{conn: conn} do
    {:ok, view, _} = live(conn, ~p"/")
    render_change(view, "search", %{"q" => "frank nelson"})
    html = render_async(view)
    assert html =~ ~p"/committees/1457476"

    {:ok, page, _} = live(conn, ~p"/committees/1457476")
    assert has_element?(page, "#committee-name", "CASTILLO FOR ASSEMBLY 2024")
    assert has_element?(page, "#committee-filings", "10,492.91")
    assert has_element?(page, "#committee-gift-list a[href*='filingid=2827541&amendid=1']")
    assert has_element?(page, "#committee-filing-history", "35")
    assert has_element?(page, "#committee-filing-history a[href*='/filings/1457476']")
    assert has_element?(page, "#committee-spending", "1,762.95")
    assert has_element?(page, "#committee-spending-list a[href*='filingid=2827541&amendid=1']")
    assert has_element?(page, "#committee-contributions-made", "No contributions made")
    assert has_element?(page, "#committee-cash-on-hand", "3,766.65")
  end

  test "unknown filer renders not-found text, not a crash", %{conn: conn} do
    {:ok, page, _} = live(conn, ~p"/committees/0")
    assert has_element?(page, "#committee-page", "No committee found")
  end
end
