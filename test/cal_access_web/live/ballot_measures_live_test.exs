defmodule CalAccessWeb.BallotMeasuresLiveTest do
  use CalAccessWeb.ConnCase, async: true
  import Phoenix.LiveViewTest

  test "measures page lists Prop 36 with its official title and links to its page", %{conn: conn} do
    {:ok, page, html} = live(conn, "/measures")
    assert html =~ "Not yet checked against official filings"
    assert has_element?(page, "#ballot-measures-props a[href='/measures/P%7C36']", "Prop 36")
    assert has_element?(page, "#ballot-measures-props", "Allows Felony Charges")
    assert has_element?(page, "#ballot-measures-props", "3 committees in support")
    assert has_element?(page, "#ballot-measures-props", "1 committee opposed")
    assert has_element?(page, "#ballot-measures-other", "Measure YM")
    refute html =~ "Measure 36"
  end

  test "measure page shows Support and Oppose side by side, no side total", %{conn: conn} do
    {:ok, page, html} = live(conn, "/measures/P|36")
    assert has_element?(page, "#measure-title", "Allows Felony Charges")
    assert has_element?(page, "#measure-support a[href='/committees/1457476']")
    assert has_element?(page, "#measure-oppose a[href='/committees/1474415']")
    assert has_element?(page, "#measure-support", "Biggest donors")
    assert has_element?(page, "a[href^='https://vigarchive.sos.ca.gov']", "Official voter guide")
    refute html =~ "Total"
  end

  test "unknown measure says so", %{conn: conn} do
    {:ok, _page, html} = live(conn, "/measures/P|999")
    assert html =~ "No measure found"
  end
end
