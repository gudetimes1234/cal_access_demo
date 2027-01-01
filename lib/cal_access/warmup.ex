defmodule CalAccess.Warmup do
  @moduledoc """
  The SQLite file (795 MB) is baked into the image and lives on a freshly
  started machine's ephemeral disk -- nothing has ever read it, so the
  first real visitor's query pays for every page fault from disk. This
  warms the OS page cache with the search indexes (about 180 MB; the whole
  file no longer fits the 512 MB machine) and the SQLite query planner,
  right after boot, in the background, without delaying the server.

  Run as `{Task, &run/0}` in `CalAccess.Application` -- a `Task` child's
  default restart is `:temporary`, so finishing normally is not a crash.
  """
  require Logger
  alias CalAccess.Repo

  def run do
    {time_us, _} =
      :timer.tc(fn ->
        # The file (795 MB) no longer fits the 512 MB machine's page cache, so
        # reading all of it evicts what the first searches need. Prime only
        # the search indexes (~180 MB) instead.
        warm_tables()
        warm_queries()
      end)

    Logger.info("warmup: read file + primed queries in #{Float.round(time_us / 1000, 1)} ms")
  end

  # Sequential reads of the index tables the searches hit first.
  defp warm_tables do
    for table <- ~w(donor_fts_data employer_fts_data filing_name_fts_data filings filers) do
      Repo.query("SELECT count(*) FROM #{table}", [])
    end

    # Walks the two index b-trees end to end.
    Repo.query(
      "SELECT count(*) FROM contributions INDEXED BY contributions_amount_idx WHERE amount_cents >= 0",
      []
    )

    Repo.query(
      "SELECT count(DISTINCT ctrib_city COLLATE NOCASE) FROM contributions INDEXED BY contributions_city_idx",
      []
    )

    Repo.query(
      "SELECT count(*) FROM contributions INDEXED BY contributions_id_amount_idx WHERE id > 0",
      []
    )
  rescue
    e -> Logger.warning("warmup: table priming failed: #{Exception.message(e)}")
  end

  defp warm_queries do
    for word <- ["dav", "smi", "jon", "mar"] do
      Repo.query("SELECT rowid FROM donor_fts WHERE donor_fts MATCH ? LIMIT 1", [~s("#{word}")])
    end

    for word <- ["ret", "sel", "inc", "goo"] do
      Repo.query("SELECT rowid FROM employer_fts WHERE employer_fts MATCH ? LIMIT 1", [
        ~s("#{word}")
      ])
    end

    Repo.query("SELECT rowid FROM filing_name_fts WHERE filing_name_fts MATCH ? LIMIT 1", [
      ~s("com")
    ])

    Repo.query("SELECT count(*) FROM contributions LIMIT 1", [])
    Repo.query("SELECT count(*) FROM filings LIMIT 1", [])
    Repo.query("SELECT count(*) FROM filing_totals LIMIT 1", [])
  rescue
    e -> Logger.warning("warmup: priming queries failed: #{Exception.message(e)}")
  end
end
