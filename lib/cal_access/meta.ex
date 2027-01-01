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
  def data_as_of do
    case :persistent_term.get({__MODULE__, :data_as_of}, :miss) do
      :miss ->
        value =
          try do
            get("data_as_of")
          rescue
            _ -> nil
          end

        if value, do: :persistent_term.put({__MODULE__, :data_as_of}, value)
        value

      value ->
        value
    end
  end
end
