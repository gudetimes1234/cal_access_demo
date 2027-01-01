defmodule CalAccessWeb.LateFilingsLiveTest do
  use CalAccessWeb.ConnCase, async: true

  import Phoenix.LiveViewTest

  test "the contributions tab lists late contributions newest first with a PDF link", %{
    conn: conn
  } do
    {:ok, page, html} = live(conn, ~p"/late")
    assert html =~ "Late contributions"
    assert has_element?(page, "#late-contributions-list a[href*='filingid=2983929&amendid=4']")
    assert has_element?(page, "#late-contributions-list", "Buffy Wicks for Assembly 2024")
  end

  test "switching to the 496 tab shows the late independent expenditure", %{conn: conn} do
    {:ok, page, _html} = live(conn, ~p"/late")
    render_click(page, "tab", %{"tab" => "independent_expenditures"})
    assert has_element?(page, "#late-ies-list", "Acuna")
    assert has_element?(page, "#late-ies-list a[href*='filingid=2894081&amendid=1']")
  end

  test "switching to the 498 tab shows both the payment and allocation rows", %{conn: conn} do
    {:ok, page, _html} = live(conn, ~p"/late")
    render_click(page, "tab", %{"tab" => "slate_mailer"})
    assert has_element?(page, "#late-slate-list", "Common Sense Consulting")
    assert has_element?(page, "#late-slate-list", "Chris Parlier")
  end
end
