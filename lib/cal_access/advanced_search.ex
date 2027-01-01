defmodule CalAccess.AdvancedSearch do
  @moduledoc """
  Gift search by donor, employer, city, recipient, amount and date
  (docs/rules.md "Advanced search").

  Same rows and rules as donor search: the loaded `contributions` table,
  flagged Form 496 gifts shown with their label and never in any subtotal
  (this page shows no subtotal at all). Returns the 50 largest matches by
  amount; `more?` says whether a 51st exists. Every text field goes through
  the `gift_fts` trigram index, so each needs 3 characters or more.
  """

  alias CalAccess.Repo

  @limit 50
  @min_len 3
  @text_fields [
    {:donor, "donor_name"},
    {:employer, "ctrib_emp"},
    {:city, "ctrib_city"},
    {:recipient, "recipient_naml"}
  ]
  @pdf_url_format ~c"https://cal-access.sos.ca.gov/PDFGen/pdfgen.prg?filingid=~s&amendid=~s"

  @doc """
  `params` is a map with string keys: "donor", "employer", "city",
  "recipient", "amount_min", "amount_max", "date_from", "date_to".
  Returns `{:ok, %{rows, more?, ms, criteria}}`, `{:error, :empty}` when
  nothing was asked, or `{:error, {:too_short, field}}`.
  """
  def search(params) when is_map(params) do
    with {:ok, text} <- text_criteria(params),
         {:ok, ranges} <- range_criteria(params),
         :ok <- not_empty(text, ranges) do
      {joins, join_params} = text_joins(text)
      {where, where_params} = where_clauses(text, ranges)

      select = """
      SELECT c.amount_cents, c.rcpt_date, c.donor_name, c.ctrib_emp, c.ctrib_city, c.ctrib_st,
             c.recipient_naml, f.filer_id, c.filing_id, c.amend_id,
             c.unmatched_496_in_period, c.possible_duplicate_496, c.date_outside_period,
             (SELECT g.id FROM donor_groups g
               WHERE g.ctrib_naml IS c.ctrib_naml AND g.ctrib_namf IS c.ctrib_namf
                 AND g.ctrib_city IS c.ctrib_city AND g.ctrib_emp IS c.ctrib_emp) AS donor_group_id
      """

      # Text + amount only: rank through the covering (id, amount) index and
      # read full rows for the final 51 (never the table per candidate).
      # Anything with a date or city predicate needs table columns to filter,
      # so it ranks the plain way (those paths were fast anyway).
      {sql, params} =
        if joins != "" and is_nil(ranges[:date_from]) and is_nil(ranges[:date_to]) and
             is_nil(text[:city]) do
          inner_joins =
            joins
            |> String.replace(" = c.id", " = c2.id")
            |> String.replace(" = c.filing_id", " = c2.filing_id")

          {inner_where, inner_params} =
            where_clauses(%{}, Map.take(ranges, [:amount_min, :amount_max]))

          inner_where = String.replace(inner_where, "c.amount_cents", "c2.amount_cents")

          {"""
           #{select}
           FROM (SELECT c2.id FROM contributions c2 INDEXED BY contributions_id_amount_idx
                 #{inner_joins}
                 #{inner_where}
                 ORDER BY c2.amount_cents DESC, c2.id
                 LIMIT #{@limit + 1}) top
           JOIN contributions c ON c.id = top.id
           LEFT JOIN filings f ON f.filing_id = c.filing_id
           ORDER BY c.amount_cents DESC, c.id
           """, join_params ++ inner_params}
        else
          {"""
           #{select}
           FROM contributions c
           #{joins}
           LEFT JOIN filings f ON f.filing_id = c.filing_id
           #{where}
           ORDER BY c.amount_cents DESC, c.id
           LIMIT #{@limit + 1}
           """, join_params ++ where_params}
        end

      {us, %{rows: rows}} = :timer.tc(fn -> Repo.query!(sql, params, timeout: 20_000) end)

      {:ok,
       %{
         rows: rows |> Enum.take(@limit) |> Enum.map(&row/1),
         more?: length(rows) > @limit,
         ms: div(us, 1000),
         criteria: Map.merge(text, ranges)
       }}
    end
  end

  # Donor and employer: trigram FTS joins on the gift row. Recipient: trigram
  # FTS over the 9,346 filing cover names, then the gift's filing_id. City:
  # whole name, case-insensitive, through contributions_city_idx (no FTS).
  defp text_joins(text) do
    [
      text[:donor] &&
        {"JOIN (SELECT rowid AS id FROM donor_fts WHERE donor_fts MATCH ?) d ON d.id = c.id",
         fts_words(text[:donor])},
      text[:employer] &&
        {"JOIN (SELECT rowid AS id FROM employer_fts WHERE employer_fts MATCH ?) e ON e.id = c.id",
         fts_words(text[:employer])},
      text[:recipient] &&
        {"JOIN (SELECT DISTINCT fl.filing_id FROM filings fl JOIN (SELECT rowid AS id FROM filing_name_fts WHERE filing_name_fts MATCH ?) r ON r.id = fl.id) rf ON rf.filing_id = c.filing_id",
         fts_words(text[:recipient])}
    ]
    |> Enum.reject(&is_nil/1)
    |> Enum.reduce({"", []}, fn {sql, param}, {acc_sql, acc_params} ->
      {acc_sql <> "\n" <> sql, acc_params ++ [param]}
    end)
  end

  defp where_clauses(text, ranges) do
    clauses =
      [
        {"c.ctrib_city = ? COLLATE NOCASE", text[:city]},
        {"c.amount_cents >= ?", ranges[:amount_min]},
        {"c.amount_cents <= ?", ranges[:amount_max]},
        {"c.rcpt_date >= ?", ranges[:date_from]},
        {"c.rcpt_date <= ?", ranges[:date_to]}
      ]
      |> Enum.reject(fn {_, v} -> is_nil(v) end)

    case clauses do
      [] -> {"", []}
      cs -> {"WHERE " <> Enum.map_join(cs, " AND ", &elem(&1, 0)), Enum.map(cs, &elem(&1, 1))}
    end
  end

  # FTS5 query: each word of 3+ characters quoted and ANDed.
  defp fts_words(v) do
    v
    |> String.split(~r/\s+/, trim: true)
    |> Enum.filter(&(String.length(&1) >= @min_len))
    |> case do
      [] -> [v]
      ws -> ws
    end
    |> Enum.map_join(" AND ", &("\"" <> String.replace(&1, "\"", "\"\"") <> "\""))
  end

  defp text_criteria(params) do
    Enum.reduce_while(@text_fields, {:ok, %{}}, fn {key, _col}, {:ok, acc} ->
      case params |> Map.get(to_string(key), "") |> to_string() |> String.trim() do
        "" -> {:cont, {:ok, acc}}
        v when key != :city and byte_size(v) < @min_len -> {:halt, {:error, {:too_short, key}}}
        v -> {:cont, {:ok, Map.put(acc, key, v)}}
      end
    end)
  end

  defp range_criteria(params) do
    ranges =
      %{
        amount_min: money_cents(Map.get(params, "amount_min")),
        amount_max: money_cents(Map.get(params, "amount_max")),
        date_from: iso_date(Map.get(params, "date_from")),
        date_to: iso_date(Map.get(params, "date_to"))
      }
      |> Enum.reject(fn {_, v} -> is_nil(v) end)
      |> Map.new()

    {:ok, ranges}
  end

  defp not_empty(text, ranges) when map_size(text) == 0 and map_size(ranges) == 0,
    do: {:error, :empty}

  defp not_empty(_, _), do: :ok

  defp money_cents(nil), do: nil

  defp money_cents(s) do
    case s |> to_string() |> String.replace(~r/[$,\s]/, "") |> Decimal.parse() do
      {d, ""} -> d |> Decimal.mult(100) |> Decimal.round(0) |> Decimal.to_integer()
      _ -> nil
    end
  end

  defp iso_date(nil), do: nil

  defp iso_date(s) do
    case Date.from_iso8601(String.trim(to_string(s))) do
      {:ok, d} -> Date.to_iso8601(d)
      _ -> nil
    end
  end

  defp row([
         cents,
         date,
         donor,
         emp,
         city,
         st,
         recipient,
         filer_id,
         filing_id,
         amend_id,
         unm,
         dup,
         typo,
         gid
       ]) do
    %{
      amount: CalAccess.Search.cents_to_decimal(cents),
      rcpt_date: date,
      date_may_be_typo: typo == 1,
      donor: donor,
      donor_group_id: gid,
      employer: emp,
      city: city,
      state: st,
      recipient: recipient || "(no cover page)",
      recipient_filer_id: filer_id,
      filing_id: filing_id,
      amend_id: amend_id,
      flag_label:
        cond do
          unm == 1 -> "unmatched 496"
          dup == 1 -> "possible duplicate 496"
          true -> nil
        end,
      pdf_url:
        :io_lib.format(@pdf_url_format, [to_string(filing_id), to_string(amend_id)])
        |> IO.iodata_to_binary()
    }
  end
end
