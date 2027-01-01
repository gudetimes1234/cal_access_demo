defmodule CalAccess.Ingest.Parser do
  @moduledoc """
  Pure. Turns one raw TSV line into COPY row iodata, or a reject.
  No database calls; unit-testable without Postgres.
  """

  @type reject :: {pos_integer(), String.t() | nil, String.t()}

  @doc """
  Parses one line (still carrying its line ending) into either:

    * `{:ok, iodata}` — a COPY text-format row (tab-delimited,
      `ingest_run_id` and `line_number` prepended), or
    * `{:reject, {line_no, column_name_or_nil, reason}}`

  `spec` comes from `CalAccess.Ingest.Columns.spec/1`.
  """
  @spec parse_line(String.t(), pos_integer(), integer(), map()) ::
          {:ok, iodata()} | {:reject, reject()}
  def parse_line(line, line_no, run_id, spec) do
    {stripped, crlf?} = strip_eol(line)

    cond do
      not String.valid?(stripped) ->
        {:reject, {line_no, nil, "not valid UTF-8"}}

      # A NUL byte is valid UTF-8, but Postgres text columns can never
      # store one ("character_not_in_repertoire" at COPY time), so it
      # must be caught here instead of failing the whole COPY mid-stream.
      :binary.match(stripped, "\0") != :nomatch ->
        {:reject,
         {line_no, nil, "contains a NUL byte (0x00), which Postgres text columns cannot store"}}

      true ->
        fields = :binary.split(stripped, "\t", [:global])
        check_fields(fields, line_no, run_id, spec, crlf?)
    end
  end

  defp strip_eol(line) do
    line = String.trim_trailing(line, "\n")

    if String.ends_with?(line, "\r") do
      {String.trim_trailing(line, "\r"), true}
    else
      {line, false}
    end
  end

  defp check_fields(fields, line_no, run_id, spec, crlf?) do
    count = length(fields)

    if count != spec.expected_fields do
      {:reject, field_count_reject(fields, count, line_no, spec, crlf?)}
    else
      with :ok <- check_key(fields, spec.filing_id_index, "FILING_ID", ~r/^\d+$/),
           :ok <- check_key(fields, spec.amend_id_index, "AMEND_ID", ~r/^\d{1,9}$/),
           :ok <- check_line_item(fields, spec) do
        {:ok, to_copy_row(fields, line_no, run_id, spec)}
      end
      |> case do
        {:ok, _} = ok -> ok
        {:error, {col, reason}} -> {:reject, {line_no, col, reason}}
      end
    end
  end

  defp field_count_reject(fields, count, line_no, spec, crlf?) do
    base = "expected #{spec.expected_fields} tab-separated fields, found #{count}"

    base =
      if not crlf? do
        base <>
          "; line ends without CR, so a field likely contains a line break continuing on the next line"
      else
        base
      end

    base =
      if spec.kind == :cvr do
        filing = Enum.at(fields, 0)
        amend = Enum.at(fields, 1)

        if filing =~ ~r/^\d+$/ and amend =~ ~r/^\d+$/ do
          base <> " (FILING_ID #{filing}, AMEND_ID #{amend} from the first two fields)"
        else
          base
        end
      else
        base
      end

    {line_no, nil, base}
  end

  defp check_key(_fields, nil, _name, _re), do: :ok

  defp check_key(fields, index, name, re) do
    value = Enum.at(fields, index, "")

    if value =~ re do
      :ok
    else
      {:error, {name, "#{name} blank or not in the expected format"}}
    end
  end

  defp check_line_item(_fields, %{kind: :cvr}), do: :ok

  defp check_line_item(fields, %{line_item_index: index}) do
    value = Enum.at(fields, index, "")

    if value == "" do
      {:error, {"LINE_ITEM", "LINE_ITEM is blank"}}
    else
      :ok
    end
  end

  defp to_copy_row(fields, line_no, run_id, spec) do
    fields =
      if MapSet.size(spec.drop_indexes) > 0 do
        fields
        |> Enum.with_index()
        |> Enum.reject(fn {_f, i} -> MapSet.member?(spec.drop_indexes, i) end)
        |> Enum.map(fn {f, _i} -> f end)
      else
        fields
      end

    [
      Integer.to_string(run_id),
      ?\t,
      Integer.to_string(line_no),
      ?\t,
      Enum.map_intersperse(fields, ?\t, &copy_field/1),
      ?\n
    ]
  end

  @doc false
  def copy_field(""), do: "\\N"

  def copy_field(f) do
    case :binary.match(f, ["\\", "\r"]) do
      :nomatch ->
        f

      _ ->
        f
        |> String.replace("\\", "\\\\")
        |> String.replace("\r", "\\r")
    end
  end

  @doc """
  Parses a chunk of `[{line, line_no}]` and returns `{iodata, staged_count, rejects}`.
  """
  @spec process_chunk([{String.t(), pos_integer()}], integer(), map()) ::
          {iodata(), non_neg_integer(), [reject()]}
  def process_chunk(chunk, run_id, spec) do
    Enum.reduce(chunk, {[], 0, []}, fn {line, line_no}, {rows, staged, rejects} ->
      case parse_line(line, line_no, run_id, spec) do
        {:ok, row} -> {[row | rows], staged + 1, rejects}
        {:reject, {_, col, reason}} -> {rows, staged, [{line_no, col, reason} | rejects]}
      end
    end)
    |> then(fn {rows, staged, rejects} -> {Enum.reverse(rows), staged, Enum.reverse(rejects)} end)
  end
end
