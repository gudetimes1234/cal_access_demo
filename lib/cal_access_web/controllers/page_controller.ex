defmodule CalAccessWeb.PageController do
  use CalAccessWeb, :controller

  def home(conn, _params) do
    render(conn, :home)
  end
end
