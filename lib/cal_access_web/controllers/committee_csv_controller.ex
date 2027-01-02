defmodule CalAccessWeb.CommitteeCsvController do
  @moduledoc """
  CSV download for a committee's "Money received" table
  (`CalAccessWeb.CommitteeLive`'s `:received` view). Same sort/filter
  whitelist as the LiveView (via `CalAccess.Filers.parse_sort/1` etc.),
  but returns EVERY matching row, not just one page -- streamed in
  batches of `@batch_size` rows straight from SQLite, so a committee with
  120,000+ gifts is never pulled into memory as one Elixir list.

  Never: no address, ZIP, phone or email column (none of those are
  loaded into `contributions` to begin with -- see `pragma table_info`).
  """

  use CalAccessWeb, :controller

  alias CalAccess.Filers

  @batch_size 2000

  @header [
    "Contributor name",
    "Type",
    "City",
    "State",
    "Employer",
    "Occupation",
    "Amount",
    "Gift date",
    "Filed date",
    "Transaction number",
    "Contributor committee ID",
    "Filing link"
  ]

  def received(conn, %{"filer_id" => filer_id} = params) do
    sort = Filers.parse_sort(Map.get(params, "sort", "amount"))
    dir = Filers.parse_dir(Map.get(params, "dir", "desc"))
    type_filter = Filers.parse_type_filter(Map.get(params, "type", "all"))

    conn =
      conn
      |> put_resp_content_type("text/csv", "utf-8")
      |> put_resp_header(
        "content-disposition",
        ~s(attachment; filename="#{filer_id}-money-received.csv")
      )
      |> send_chunked(200)

    {:ok, conn} = chunk(conn, to_csv_row(@header))

    stream_batches(conn, filer_id, sort, dir, type_filter, 0)
  end

  defp stream_batches(conn, filer_id, sort, dir, type_filter, offset) do
    rows = Filers.fetch_gift_rows(filer_id, sort, dir, type_filter, @batch_size, offset)

    case rows do
      [] ->
        conn

      rows ->
        body = rows |> Enum.map(&gift_to_csv_row/1) |> IO.iodata_to_binary()

        case chunk(conn, body) do
          {:ok, conn} ->
            if length(rows) < @batch_size do
              conn
            else
              stream_batches(conn, filer_id, sort, dir, type_filter, offset + @batch_size)
            end

          {:error, :closed} ->
            conn
        end
    end
  end

  @doc "Exposed for the formula-injection unit test -- turns one mapped gift row into its CSV line."
  def gift_to_csv_row(g) do
    to_csv_row([
      text_field(g.donor),
      g.type_label,
      text_field(g.city),
      g.state,
      text_field(g.employer),
      text_field(g.occupation),
      money_plain(g.amount),
      g.rcpt_date,
      g.filed_date,
      g.tran_id,
      g.contributor_cmte_id,
      g.pdf_url
    ])
  end

  defp money_plain(nil), do: nil
  defp money_plain(d), do: Decimal.to_string(d, :normal)

  defp to_csv_row(fields) do
    fields
    |> Enum.map(&csv_field/1)
    |> Enum.join(",")
    |> Kernel.<>("\r\n")
  end

  defp csv_field(nil), do: ""
  defp csv_field(field), do: field |> to_string() |> escape_csv()

  # Formula-injection protection: a leading =, +, - or @ makes some
  # spreadsheet apps run the cell as a formula. Prefixing with a straight
  # quote forces it to be read as plain text instead. Only the 4 free-text
  # fields the state lets a filer type (contributor name, city, employer,
  # occupation) ever get this -- never the numeric/date/link columns.
  defp text_field(nil), do: nil

  defp text_field(s) do
    if String.starts_with?(String.trim_leading(s), ["=", "+", "-", "@"]) do
      "'" <> s
    else
      s
    end
  end

  defp escape_csv(s) do
    if String.contains?(s, [",", "\"", "\n", "\r"]) do
      "\"" <> String.replace(s, "\"", "\"\"") <> "\""
    else
      s
    end
  end
end
