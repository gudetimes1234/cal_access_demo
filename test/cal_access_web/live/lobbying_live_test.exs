defmodule CalAccessWeb.LobbyingLiveTest do
  use CalAccessWeb.ConnCase, async: true
  import Phoenix.LiveViewTest

  test "lobbying index opens with lists to click and both totals", %{conn: conn} do
    {:ok, page, html} = live(conn, "/lobbying")
    assert html =~ "Firms said they received"
    assert html =~ "never added up"

    assert has_element?(
             page,
             "#lobbying-top-firms a[href='/lobbying/firms/F90001']",
             "Acme Advocacy LLC"
           )

    assert has_element?(page, "#lobbying-top-employers a[href='/lobbying/employers/E90001']")
    assert has_element?(page, "#lobbying-excluded", "period crosses a cycle edge")
  end

  test "firm page shows both sides per employer and filings with PDF links", %{conn: conn} do
    {:ok, page, html} = live(conn, "/lobbying/firms/F90001")
    assert has_element?(page, "#lobbying-filer-total", "$2,500.00")
    assert has_element?(page, "#lobbying-pairs a[href='/lobbying/employers/E90002']")
    assert html =~ "filingid=9000001"
    refute html =~ "Total paid and received"
  end

  test "lists page and unknown filer", %{conn: conn} do
    {:ok, page, _} = live(conn, "/lobbying/employers")
    assert has_element?(page, "#lobbying-list a[href='/lobbying/employers/E90001']")
    {:ok, _page, html} = live(conn, "/lobbying/employers/none")
    assert html =~ "No employer found"
  end
end
