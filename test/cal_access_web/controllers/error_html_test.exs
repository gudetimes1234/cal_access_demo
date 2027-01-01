defmodule CalAccessWeb.ErrorHTMLTest do
  use CalAccessWeb.ConnCase, async: true

  # Bring render_to_string/4 for testing custom views
  import Phoenix.Template, only: [render_to_string: 4]

  test "renders 404.html as a plain page with a way home" do
    html = render_to_string(CalAccessWeb.ErrorHTML, "404", "html", [])
    assert html =~ "No page at this address"
    assert html =~ ~s(href="/")
  end

  test "renders 500.html as 'This page did not load', never a path or code" do
    html = render_to_string(CalAccessWeb.ErrorHTML, "500", "html", [])
    assert html =~ "This page did not load"
    refute html =~ "lib/"
    refute html =~ "Elixir."
  end

  test "other statuses stay a plain status line" do
    assert render_to_string(CalAccessWeb.ErrorHTML, "403", "html", []) == "Forbidden"
  end
end
