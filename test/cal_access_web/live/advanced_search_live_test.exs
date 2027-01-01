defmodule CalAccessWeb.AdvancedSearchLiveTest do
  use CalAccessWeb.ConnCase, async: true
  import Phoenix.LiveViewTest

  test "submits a search and lists results with PDF links", %{conn: conn} do
    {:ok, page, html} = live(conn, "/search")
    assert html =~ "Not yet checked against official filings"

    page |> form("#advanced-search-form", %{"donor" => "artega"}) |> render_submit()
    html = render(page)
    assert html =~ "Artega"
    assert html =~ "pdfgen.prg"
    refute html =~ "Subtotal"
  end
end
