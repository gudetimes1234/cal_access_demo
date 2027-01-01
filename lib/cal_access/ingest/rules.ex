defmodule CalAccess.Ingest.Rules do
  @moduledoc """
  Pure classification rules. No database calls. The single source of truth
  for which bucket names are known and what each counts toward; the DuckDB
  script priv/duckdb_ingest/02_classify.sql applies them.
  """

  @doc """
  Parses a `"YYYY-YYYY"` election-cycle string into a `{from, to}` date
  range covering the whole two years: `~D[2023-01-01]` through
  `~D[2024-12-31]` for `"2023-2024"`.

  Requires y2 == y1 + 1 and y1 odd (CalAccess cycles start on odd years).
  """
  @spec cycle_range(String.t()) :: {Date.t(), Date.t()}
  def cycle_range(cycle) do
    case Regex.run(~r/^(\d{4})-(\d{4})$/, cycle) do
      [_, y1_str, y2_str] ->
        y1 = String.to_integer(y1_str)
        y2 = String.to_integer(y2_str)

        if y2 == y1 + 1 and rem(y1, 2) == 1 do
          {Date.new!(y1, 1, 1), Date.new!(y2, 12, 31)}
        else
          raise ArgumentError,
                "invalid cycle #{inspect(cycle)}: expected YYYY-YYYY with the second year " <>
                  "one more than an odd first year"
        end

      _ ->
        raise ArgumentError, "invalid cycle #{inspect(cycle)}: expected YYYY-YYYY"
    end
  end

  @doc """
  The four-way decision for an F496P3 row (D9), given whether its
  receipt date falls inside a same-filer F460 reporting period
  (`covered?`) and whether it matches a counted A/C line (`matched?`).
  """
  @spec classify_496(boolean(), boolean()) :: %{
          bucket: String.t(),
          unmatched_496_in_period: boolean(),
          possible_duplicate_496: boolean()
        }
  def classify_496(true, true) do
    %{bucket: "superseded_496_dup", unmatched_496_in_period: false, possible_duplicate_496: false}
  end

  def classify_496(true, false) do
    %{bucket: "loaded", unmatched_496_in_period: true, possible_duplicate_496: false}
  end

  def classify_496(false, true) do
    %{bucket: "loaded", unmatched_496_in_period: false, possible_duplicate_496: true}
  end

  def classify_496(false, false) do
    %{bucket: "loaded", unmatched_496_in_period: false, possible_duplicate_496: false}
  end

  @doc "Every bucket name a staged RCPT row may end up with."
  def rcpt_buckets do
    ~w(loaded out_of_cycle superseded_amendment superseded_memo_x superseded_496_dup
       excluded_form_type rejected)
  end

  @doc "Every bucket name a staged CVR row may end up with."
  def cvr_buckets, do: ~w(loaded not_needed superseded)

  @doc "Maps an RCPT bucket name to the ingest_runs counter column it rolls up into."
  def rcpt_counter("loaded"), do: :rcpt_rows_loaded
  def rcpt_counter("out_of_cycle"), do: :rcpt_rows_out_of_cycle
  def rcpt_counter("superseded_amendment"), do: :rcpt_rows_superseded
  def rcpt_counter("superseded_memo_x"), do: :rcpt_rows_superseded
  def rcpt_counter("superseded_496_dup"), do: :rcpt_rows_superseded
  def rcpt_counter("excluded_form_type"), do: :rcpt_rows_excluded_form_type
  def rcpt_counter("rejected"), do: :rcpt_rows_rejected

  @doc "Maps a CVR bucket name to the ingest_runs counter column it rolls up into."
  def cvr_counter("loaded"), do: :cvr_rows_loaded
  def cvr_counter("not_needed"), do: :cvr_rows_not_needed
  def cvr_counter("superseded"), do: :cvr_rows_superseded
end
