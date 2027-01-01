defmodule CalAccessWeb.SurpriseController do
  @moduledoc "Redirects to a random committee that has gifts. Committees only, never a person."
  use CalAccessWeb, :controller

  def index(conn, _params) do
    case CalAccess.Explore.random_committee_id() do
      nil ->
        conn |> put_flash(:error, "No committee with gifts is loaded.") |> redirect(to: ~p"/")

      id ->
        redirect(conn, to: ~p"/committees/#{id}")
    end
  end
end
