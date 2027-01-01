defmodule CalAccess.Warmup do
  @moduledoc """
  The SQLite file (311 MB) is baked into the image and lives on a freshly
  started machine's ephemeral disk -- nothing has ever read it, so the
  first real visitor's query pays for every page fault from disk. This
  warms the OS page cache (one sequential read of the whole file) and the
  SQLite query planner (one representative FTS5 and one table query)
  right after boot, in the background, without delaying the server.

  Run as `{Task, &run/0}` in `CalAccess.Application` -- a `Task` child's
  default restart is `:temporary`, so finishing normally is not a crash.
  """
  require Logger
  alias CalAccess.Repo

  def run do
    {time_us, _} =
      :timer.tc(fn ->
        read_whole_file()
        warm_queries()
      end)

    Logger.info("warmup: read file + primed queries in #{Float.round(time_us / 1000, 1)} ms")
  end

  defp read_whole_file do
    [database: path] =
      Application.get_env(:cal_access, CalAccess.Repo, database: nil) |> Keyword.take([:database])

    if path && File.exists?(path) do
      path
      |> File.stream!(4 * 1_048_576)
      |> Stream.run()
    end
  rescue
    e -> Logger.warning("warmup: could not pre-read the database file: #{Exception.message(e)}")
  end

  defp warm_queries do
    for word <- ["dav", "smi", "jon", "mar"] do
      Repo.query("SELECT rowid FROM donor_fts WHERE donor_fts MATCH ? LIMIT 1", [~s("#{word}")])
    end

    Repo.query("SELECT count(*) FROM contributions LIMIT 1", [])
    Repo.query("SELECT count(*) FROM filings LIMIT 1", [])
    Repo.query("SELECT count(*) FROM filing_totals LIMIT 1", [])
  rescue
    e -> Logger.warning("warmup: priming queries failed: #{Exception.message(e)}")
  end
end
