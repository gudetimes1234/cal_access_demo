defmodule CalAccess.DataCase do
  @moduledoc """
  This module defines the setup for tests requiring
  access to the application's data layer.

  You may define functions here to be used as helpers in
  your tests.

  Tests read the small SQLite fixture `tmp/test_fixture.sqlite3`
  (built from test/support/fixture.sql) read-only, so they can run async.
  """

  use ExUnit.CaseTemplate

  using do
    quote do
      alias CalAccess.Repo

      import Ecto
      import Ecto.Changeset
      import Ecto.Query
      import CalAccess.DataCase
    end
  end

  # The test database is a read-only SQLite fixture built once by
  # `mix calaccess.test_fixture` (see the `test` alias in mix.exs); nothing
  # writes to it, so there is no sandbox to set up.
end
