defmodule CalAccess.Ingest.Stage do
  @moduledoc """
  Header check, COPY stream into `stg_rcpt`/`stg_cvr`, saving parse
  rejects, and checking the staged count against what was read.
  """

  alias CalAccess.Ingest.{Columns, Parser, Tally}
  alias CalAccess.Ingest.Halt
  alias CalAccess.Repo

  @doc """
  Reads the first line of `path`, strips CR/LF, splits on tab, upcases,
  and raises if it doesn't exactly match the expected header for `kind`.
  """
  def check_header!(path, kind) do
    expected = if kind == :rcpt, do: Columns.rcpt_header(), else: Columns.cvr_header()

    fd = File.open!(path, [:read, :raw, :binary, :read_ahead])
    line = IO.binread(fd, :line)
    File.close(fd)

    actual =
      line
      |> to_string()
      |> String.trim_trailing("\n")
      |> String.trim_trailing("\r")
      |> String.split("\t")
      |> Enum.map(&String.upcase/1)

    if actual != expected do
      raise "schema drift: #{kind} header does not match expected columns.\n" <>
              "expected: #{inspect(expected)}\n" <>
              "actual:   #{inspect(actual)}"
    end

    :ok
  end

  @table %{rcpt: "stg_rcpt", cvr: "stg_cvr"}
  @source_file %{rcpt: "RCPT_CD.TSV", cvr: "CVR_CAMPAIGN_DISCLOSURE_CD.TSV"}

  @doc """
  Streams `path` into staging with COPY. Returns
  `%{read:, staged:, rejected_parse:, rejects:}`.
  """
  def copy_file(run_id, kind, path) do
    spec = Columns.spec(kind)
    table = Map.fetch!(@table, kind)
    cols = Enum.join(["ingest_run_id", "line_number" | Columns.staging_columns(kind)], ", ")
    sql = "COPY #{table} (#{cols}) FROM STDIN"

    {:ok, tally} = Tally.start_link()

    {:ok, :copied} =
      Repo.transact(
        fn ->
          sink = Ecto.Adapters.SQL.stream(Repo, sql, [], timeout: :infinity, log: false)

          path
          |> File.stream!(:line, read_ahead: 1_048_576)
          |> Stream.with_index(1)
          |> Stream.drop(1)
          |> Stream.chunk_every(5_000)
          |> Stream.map(fn chunk ->
            {iodata, staged, rejects} = Parser.process_chunk(chunk, run_id, spec)
            Tally.add(tally, length(chunk), staged, rejects)
            iodata
          end)
          |> Stream.reject(&(&1 == []))
          |> Enum.into(sink)

          {:ok, :copied}
        end,
        timeout: :infinity
      )

    result = Tally.result(tally)
    Tally.stop(tally)

    save_rejects(run_id, kind, result.rejects)

    %{rows: [[staged_count]]} =
      Repo.query!("SELECT count(*) FROM #{table} WHERE ingest_run_id = $1", [run_id],
        timeout: :infinity,
        log: false
      )

    if staged_count != result.staged do
      raise Halt,
        report:
          "INGEST HALTED (run #{run_id}): staged count mismatch for #{@source_file[kind]}.\n" <>
            "  expected #{result.staged} staged rows, found #{staged_count} in #{table}.\n" <>
            "  Not done: staging kept for inspection."
    end

    %{
      read: result.read,
      staged: result.staged,
      rejected_parse: length(result.rejects),
      rejects: result.rejects
    }
  end

  defp save_rejects(_run_id, _kind, []), do: :ok

  defp save_rejects(run_id, kind, rejects) do
    source_file = Map.fetch!(@source_file, kind)

    rejects
    |> Enum.map(fn {line_number, column_name, reason} ->
      %{
        ingest_run_id: run_id,
        source_file: source_file,
        line_number: line_number,
        column_name: column_name,
        reason: reason
      }
    end)
    |> Enum.chunk_every(1_000)
    |> Enum.each(fn chunk -> Repo.insert_all("rejected_rows", chunk) end)

    :ok
  end

  @doc """
  Clears staging rows for `run_id`: TRUNCATE if no other run has rows
  in a table, otherwise DELETE WHERE ingest_run_id = run_id.
  """
  def clear(run_id) do
    for table <- ~w(stg_rcpt_class stg_cvr_class stg_rcpt stg_cvr) do
      %{rows: [[other_count]]} =
        Repo.query!("SELECT count(*) FROM #{table} WHERE ingest_run_id <> $1", [run_id])

      if other_count == 0 do
        Repo.query!("TRUNCATE #{table}")
      else
        Repo.query!("DELETE FROM #{table} WHERE ingest_run_id = $1", [run_id])
      end
    end

    :ok
  end
end
