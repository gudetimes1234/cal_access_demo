defmodule Mix.Tasks.Calaccess.TestFixture do
  @moduledoc """
  Builds the small read-only SQLite fixture the test suite reads
  (`tmp/test_fixture.sqlite3`) from the real schema (priv/sqlite/schema.sql),
  test/support/fixture.sql and the real index/FTS script (priv/sqlite/post.sql).
  Runs automatically as part of `mix test`. Needs the `sqlite3` CLI.
  """
  use Mix.Task

  @shortdoc "Build tmp/test_fixture.sqlite3 for the test suite"

  @path "tmp/test_fixture.sqlite3"

  @impl true
  def run(_args) do
    if is_nil(System.find_executable("sqlite3")),
      do: Mix.raise("sqlite3 CLI not found on PATH; tests need it to build the fixture")

    File.mkdir_p!(Path.dirname(@path))
    File.rm(@path)

    for sql <- ["priv/sqlite/schema.sql", "test/support/fixture.sql", "priv/sqlite/post.sql"] do
      {out, status} =
        System.cmd("sh", ["-c", "sqlite3 #{@path} < #{sql}"], stderr_to_stdout: true)

      if status != 0, do: Mix.raise("building test fixture failed at #{sql}:\n#{out}")
    end
  end
end
