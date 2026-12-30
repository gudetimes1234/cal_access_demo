defmodule CalAccess.Repo do
  use Ecto.Repo,
    otp_app: :cal_access,
    adapter: Ecto.Adapters.Postgres
end
