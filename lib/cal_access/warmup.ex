defmodule CalAccess.Warmup do
  @moduledoc """
  The SQLite file is baked into the image and lives on a freshly started
  machine's ephemeral disk -- nothing has read it yet, so the first real
  visitor's query pays for every page fault from disk. This warms the OS
  page cache with the search indexes (about 180 MB; the whole file no
  longer fits the 512 MB machine) and the SQLite query planner, right
  after boot, in the background.

  Visitors come first (prompt 25, part A6). The old version ran its
  queries through the Repo pool and took 42 s on a cold machine, during
  which real requests queued for a connection and timed out. Now:

    * It opens its **own** read-only SQLite connection, outside the Repo
      pool, so all pool connections stay free for visitors the whole time.
    * It runs one small step at a time and pauses between steps, so the
      disk is never saturated by warm-up alone.
    * Every step is optional: a failure is logged and skipped, never raised.

  Run as `{Task, &run/0}` in `CalAccess.Application` -- a `Task` child's
  default restart is `:temporary`, so finishing normally is not a crash.
  """
  require Logger
  alias Exqlite.Sqlite3

  @pause_ms 150
  # Fly holds the first visitor's request while the machine boots, so that
  # visitor's search always lands in the first seconds after start. Measured
  # with the warm-up starting at boot: results took 11-26 s to render on a
  # cold machine (5 runs). The warm-up's sequential reads of donor_fts_data
  # compete for the same disk as that search. Wait before starting, so the
  # first visitor has the disk to themselves.
  @start_delay_ms 20_000

  def run do
    Process.sleep(@start_delay_ms)
    path = Application.fetch_env!(:cal_access, CalAccess.Repo)[:database]

    {time_us, result} =
      :timer.tc(fn ->
        case Sqlite3.open(path, mode: :readonly) do
          {:ok, conn} ->
            try do
              steps() |> Enum.map(&run_step(conn, &1))
            after
              Sqlite3.close(conn)
            end

          {:error, reason} ->
            Logger.warning("warmup: could not open #{path}: #{inspect(reason)}")
            []
        end
      end)

    ok = Enum.count(result, &(&1 == :ok))

    Logger.info(
      "warmup: #{ok}/#{length(steps())} steps in #{Float.round(time_us / 1000, 1)} ms, " <>
        "on its own connection (pool never touched)"
    )
  end

  # Each step is one short statement. Sequential reads of the index tables
  # the searches hit first, then the queries that prime the planner.
  defp steps do
    table_scans =
      for table <- ~w(donor_fts_data employer_fts_data filing_name_fts_data filings filers) do
        {"scan #{table}", "SELECT count(*) FROM #{table}", []}
      end

    index_walks = [
      {"walk amount index",
       "SELECT count(*) FROM contributions INDEXED BY contributions_amount_idx WHERE amount_cents >= 0",
       []},
      {"walk city index",
       "SELECT count(DISTINCT ctrib_city COLLATE NOCASE) FROM contributions INDEXED BY contributions_city_idx",
       []},
      {"walk id/amount index",
       "SELECT count(*) FROM contributions INDEXED BY contributions_id_amount_idx WHERE id > 0",
       []}
    ]

    fts_probes =
      for {fts, word} <- [
            {"donor_fts", "dav"},
            {"donor_fts", "smi"},
            {"donor_fts", "jon"},
            {"donor_fts", "mar"},
            {"employer_fts", "ret"},
            {"employer_fts", "sel"},
            {"employer_fts", "inc"},
            {"employer_fts", "goo"},
            {"filing_name_fts", "com"}
          ] do
        {"probe #{fts} #{word}", "SELECT rowid FROM #{fts} WHERE #{fts} MATCH ? LIMIT 1",
         [~s("#{word}")]}
      end

    table_scans ++ index_walks ++ fts_probes
  end

  defp run_step(conn, {label, sql, params}) do
    result =
      with {:ok, stmt} <- Sqlite3.prepare(conn, sql),
           :ok <- Sqlite3.bind(stmt, params),
           {:ok, _rows} <- Sqlite3.fetch_all(conn, stmt) do
        Sqlite3.release(conn, stmt)
        :ok
      end

    case result do
      :ok -> :ok
      other -> Logger.warning("warmup: #{label} skipped: #{inspect(other)}")
    end

    Process.sleep(@pause_ms)
    result
  rescue
    e ->
      Logger.warning("warmup: #{label} skipped: #{Exception.message(e)}")
      :error
  end
end
