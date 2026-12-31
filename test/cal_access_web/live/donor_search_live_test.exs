defmodule CalAccessWeb.DonorSearchLiveTest do
  use CalAccessWeb.ConnCase

  import Phoenix.LiveViewTest

  test "GET / renders the donor search form", %{conn: conn} do
    {:ok, view, _html} = live(conn, ~p"/")

    assert has_element?(view, "#donor-search-form")
    assert has_element?(view, "#donor-search-input")
  end
end
