defmodule CalAccessWeb.CandidateBrowseTest do
  use CalAccessWeb.ConnCase, async: true
  import Phoenix.LiveViewTest

  test "candidates page opens to a list of offices, then districts, then people", %{conn: conn} do
    {:ok, page, _} = live(conn, "/candidates")
    assert has_element?(page, "#candidate-offices a", "ASSEMBLY")

    {:ok, page, _} = live(conn, "/candidates?office=ASSEMBLY")
    assert has_element?(page, "#candidate-districts a")

    [district] =
      CalAccess.Explore.districts("ASSEMBLY") |> Enum.take(1) |> Enum.map(& &1.district)

    {:ok, page, _} = live(conn, "/candidates?office=ASSEMBLY&district=#{district}")
    assert has_element?(page, "#candidate-people a[href^='/candidates/']")
  end
end
