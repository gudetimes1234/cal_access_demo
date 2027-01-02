defmodule CalAccess.Meta do
  @moduledoc """
  Build metadata written into the SQLite file's `meta` table by
  `mix calaccess.build_sqlite`: data-as-of date, zip checksum, row counts.
  """

  alias CalAccess.Repo

  @doc "All meta key/value pairs as a map of strings."
  def all do
    %{rows: rows} = Repo.query!("SELECT key, value FROM meta", [])
    Map.new(rows, fn [k, v] -> {k, v} end)
  end

  @doc "One meta value, or nil."
  def get(key) when is_binary(key) do
    case Repo.query!("SELECT value FROM meta WHERE key = ?", [key]) do
      %{rows: [[v]]} -> v
      _ -> nil
    end
  end

  @doc """
  The newest report date in the loaded filings, shown on every page.
  The file is read-only, so the value is cached for the life of the VM.
  Returns nil (and caches nothing) if the database cannot be read.
  """
  def data_as_of, do: cached(:data_as_of, "data_as_of")

  @doc """
  The newest report date among filings we actually loaded a gift from --
  shown next to `data_as_of` for comparison, never in place of it: the two
  answer different questions (see 03_load_sqlite.sql).
  """
  def newest_loaded_filing_date,
    do: cached(:newest_loaded_filing_date, "newest_loaded_filing_date")

  @doc """
  Home page hero stats (prompt 24): gifts you can search, and how well our
  itemized sums match what committees reported on their own Schedule A/C
  summary lines. `gifts` is counted live (cheap -- one indexed count); the
  match rate is the one figure from the filing-by-filing comparison done
  for prompt 22 (docs/rules.md, "Gift match rate"), not recomputed on every
  page load. If that comparison is redone, update the literal here too.
  """
  def home_stats do
    %{gifts: gift_count(), match_rate: "99.95%"}
  end

  # The clean gift count. Read from the build's own `meta` rows (three
  # primary-key lookups) instead of counting 1.1M rows: on a freshly booted
  # machine that count scanned a cold index for more than 5 s on every first
  # page load and held a pool connection while visitors queued (prompt 25,
  # part A6). The two flags never overlap (checked on the built file), so
  # loaded - unmatched - duplicates is the same number the scan gave:
  # 1,147,591 - 304 - 0 = 1,147,287. Falls back to the scan if a meta row
  # is missing (an older file).
  defp gift_count do
    cached(:gift_count, fn ->
      %{rows: rows} =
        Repo.query!(
          "SELECT key, value FROM meta WHERE key IN ('rcpt_rows_loaded', 'rcpt_unmatched_496_in_period_count', 'rcpt_possible_duplicate_496_count')",
          []
        )

      case Map.new(rows, fn [k, v] -> {k, v} end) do
        %{
          "rcpt_rows_loaded" => loaded,
          "rcpt_unmatched_496_in_period_count" => unmatched,
          "rcpt_possible_duplicate_496_count" => dups
        } ->
          String.to_integer(loaded) - String.to_integer(unmatched) - String.to_integer(dups)

        _ ->
          %{rows: [[n]]} =
            Repo.query!(
              "SELECT count(*) FROM contributions WHERE unmatched_496_in_period = 0 AND possible_duplicate_496 = 0",
              []
            )

          n
      end
    end)
  end

  defp cached(term_key, fun) when is_function(fun, 0) do
    case :persistent_term.get({__MODULE__, term_key}, :miss) do
      :miss ->
        value =
          try do
            fun.()
          rescue
            _ -> nil
          end

        if value, do: :persistent_term.put({__MODULE__, term_key}, value)
        value

      value ->
        value
    end
  end

  defp cached(term_key, meta_key) do
    case :persistent_term.get({__MODULE__, term_key}, :miss) do
      :miss ->
        value =
          try do
            get(meta_key)
          rescue
            _ -> nil
          end

        if value, do: :persistent_term.put({__MODULE__, term_key}, value)
        value

      value ->
        value
    end
  end
end
