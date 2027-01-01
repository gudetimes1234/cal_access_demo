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
