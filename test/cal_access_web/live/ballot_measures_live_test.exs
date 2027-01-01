defmodule CalAccessWeb.BallotMeasuresLiveTest do
  use CalAccessWeb.ConnCase, async: true
  import Phoenix.LiveViewTest

  test "measures page groups Prop 36 and lists the rest as written", %{conn: conn} do
    {:ok, page, html} = live(conn, "/measures")
    assert html =~ "Not yet checked against official filings"

    assert has_element?(
             page,
             "#ballot-measures-grouped",
             "Measure 36 · Statewide · election 2024-11-05"
           )

    assert has_element?(page, "#ballot-measures-other", "Measure YM")
    refute html =~ "Total"
  end
end
