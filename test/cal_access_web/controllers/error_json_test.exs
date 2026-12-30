defmodule CalAccessWeb.ErrorJSONTest do
  use CalAccessWeb.ConnCase, async: true

  test "renders 404" do
    assert CalAccessWeb.ErrorJSON.render("404.json", %{}) == %{errors: %{detail: "Not Found"}}
  end

  test "renders 500" do
    assert CalAccessWeb.ErrorJSON.render("500.json", %{}) ==
             %{errors: %{detail: "Internal Server Error"}}
  end
end
