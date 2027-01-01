defmodule CalAccessWeb.Plugs.BlockBotsTest do
  use CalAccessWeb.ConnCase, async: true

  test "a crawler gets 403 on a committee page", %{conn: conn} do
    conn =
      conn
      |> put_req_header("user-agent", "Mozilla/5.0 (compatible; Googlebot/2.1)")
      |> get(~p"/committees/1457476")

    assert conn.status == 403
    assert conn.resp_body =~ "robots.txt"
  end

  test "a browser gets the committee page", %{conn: conn} do
    conn =
      conn
      |> put_req_header(
        "user-agent",
        "Mozilla/5.0 (X11; Linux x86_64) Chrome/131.0 Safari/537.36"
      )
      |> get(~p"/committees/1457476")

    assert html_response(conn, 200) =~ "CASTILLO FOR ASSEMBLY 2024"
  end

  test "a crawler may still read the home page", %{conn: conn} do
    conn =
      conn
      |> put_req_header("user-agent", "Mozilla/5.0 (compatible; bingbot/2.0)")
      |> get(~p"/")

    assert html_response(conn, 200) =~ "donor-search-form"
  end
end
