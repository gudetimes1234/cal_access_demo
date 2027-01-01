defmodule CalAccessWeb.LayoutTest do
  use CalAccessWeb.ConnCase, async: true

  test "every page carries the project name, repo link, notice and data date", %{conn: conn} do
    for path <- [~p"/", ~p"/committees/1457476"] do
      html = conn |> get(path) |> html_response(200)
      assert html =~ "CalAccess donor search"
      assert html =~ "https://github.com/gudetimes1234/cal_access_demo"
      assert html =~ "Unofficial."
      assert html =~ "Data as of 2026-12-29"
      assert html =~ "Newest filing we loaded a gift from: 2023-08-29"
      refute html =~ "phoenixframework.org"
    end
  end
end
