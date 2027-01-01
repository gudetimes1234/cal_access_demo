defmodule CalAccessWeb.StatusControllerTest do
  use CalAccessWeb.ConnCase, async: true

  test "GET /status lists the real site's sections and their status", %{conn: conn} do
    html = conn |> get(~p"/status") |> html_response(200)

    assert html =~ "What's built so far"
    assert html =~ "Donor search"
    assert html =~ "Built"
    assert html =~ "Candidate page"
    assert html =~ "Not built"
    assert html =~ "Behested payments"
    assert html =~ "Not in export"
    assert html =~ "docs/parity.md"
  end
end
