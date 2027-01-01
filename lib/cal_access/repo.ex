defmodule CalAccess.Repo do
  use Ecto.Repo,
    otp_app: :cal_access,
    adapter: Ecto.Adapters.SQLite3
end
