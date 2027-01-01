defmodule CalAccessWeb.Plugs.BlockBots do
  @moduledoc """
  Returns 403 to known crawlers on committee pages (robots.txt already asks
  them to stay away). The donor search and paging run over the LiveView
  websocket, which crawlers do not open.
  """
  import Plug.Conn

  @bot_ua ~r/bot|crawl|spider|slurp|scrapy|python-requests|go-http-client|httpclient|curl\/|wget\//i

  def init(opts), do: opts

  def call(%Plug.Conn{path_info: ["committees" | _]} = conn, _opts) do
    ua = conn |> get_req_header("user-agent") |> List.first() |> to_string()

    if Regex.match?(@bot_ua, ua) do
      conn
      |> put_resp_content_type("text/plain")
      |> send_resp(403, "Committee pages are not served to crawlers. See /robots.txt.")
      |> halt()
    else
      conn
    end
  end

  def call(conn, _opts), do: conn
end
