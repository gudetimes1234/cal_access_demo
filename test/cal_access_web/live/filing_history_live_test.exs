defmodule CalAccessWeb.FilingHistoryLiveTest do
  use CalAccessWeb.ConnCase, async: true

  import Phoenix.LiveViewTest

  test "the full list page shows every filing and the newest filing's PDF link", %{conn: conn} do
    {:ok, page, _} = live(conn, ~p"/filings/1457476")
    assert has_element?(page, "#filing-history-page", "35")
    assert has_element?(page, "#filing-history-list a[href*='filingid=3058801&amendid=2']")
  end

  test "ActBlue California's 5 fixture filings all show up", %{conn: conn} do
    {:ok, page, _} = live(conn, ~p"/filings/1287846")
    assert has_element?(page, "#filing-history-page", "5")
    assert has_element?(page, "#filing-history-list a[href*='filingid=3214064&amendid=0']")
  end

  test "an unknown filer shows zero filings, not a crash", %{conn: conn} do
    {:ok, page, _} = live(conn, ~p"/filings/0")
    assert has_element?(page, "#filing-history-page", "0")
  end
end
