defmodule CalAccessWeb.StatusController do
  use CalAccessWeb, :controller

  alias CalAccess.Parity

  def index(conn, _params) do
    render(conn, :index, sections: Parity.sections())
  end
end
