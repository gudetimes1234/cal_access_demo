defmodule CalAccessWeb.LateFilingsComponentsTest do
  use CalAccessWeb.ConnCase, async: true

  import Phoenix.LiveViewTest

  test "the committee page's late filings block shows this committee's own late contribution", %{
    conn: conn
  } do
    {:ok, page, _html} = live(conn, ~p"/committees/1457476/late")
    assert has_element?(page, "#committee-late-filings", "Essayli For Assembly 2024")

    assert has_element?(
             page,
             "#committee-late-contributions a[href*='filingid=2876772&amendid=0']"
           )
  end

  test "a committee with no late filings says so, never zero", %{conn: conn} do
    {:ok, page, _html} = live(conn, ~p"/committees/9999999/late")
    assert has_element?(page, "#committee-late-filings", "No late filings in the cycle we loaded")
  end
end
