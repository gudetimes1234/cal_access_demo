defmodule Mix.Tasks.Calaccess.ExtractTables do
  @moduledoc """
  One command, step 1 of the Parquet/DuckDB/Postgres layer: extract EVERY
  `.TSV` table in the CalAccess export zip to Parquet, once per zip
  SHA-256. A second run against the same zip is a no-op (checks for a
  `_SUCCESS` marker in the checksum-keyed output directory first).

  Every table gets the same bare-CR fix already proven for RCPT_CD/
  CVR_CAMPAIGN_DISCLOSURE_CD in `calaccess.duckdb_ingest`
  (docs/duckdb-ingest-spike.md: 9,367 bare-CR occurrences in RCPT_CD, 1 in
  CVR_CAMPAIGN_DISCLOSURE_CD) -- applying it to all 82 tables is a no-op
  on a table that doesn't have the bug, so it's cheaper to always apply it
  than to track per-table exceptions.

  Reads every column as VARCHAR (no type inference, no column list to
  maintain per table) -- a later DuckDB query against a Parquet file casts
  what it needs, the same division of labor `calaccess.duckdb_ingest`
  already uses for RCPT_CD/CVR_CAMPAIGN_DISCLOSURE_CD (parse/cast at
  query time, not at Parquet-conversion time).

      mix calaccess.extract_tables --zip /path/to/dbwebexport.zip

  Options:

    * `--zip` - path to the export zip (required)
    * `--lake-dir` - base output directory (default "tmp/parquet-lake",
      inside this worktree, never /tmp); tables land in
      `<lake-dir>/<sha256>/<table_name>.parquet`
    * `--memory-limit` - DuckDB memory cap, default "2GB"
    * `--threads` - DuckDB thread cap, default 2
  """
  use Mix.Task

  @requirements ["compile"]

  @shortdoc "Extract every TSV table in the export zip to Parquet, once per zip checksum"

  @switches [zip: :string, lake_dir: :string, memory_limit: :string, threads: :integer]

  def run(args) do
    {opts, _rest} = OptionParser.parse!(args, strict: @switches)

    zip_path = Keyword.get(opts, :zip) || Mix.raise("--zip is required")
    lake_dir = Path.expand(Keyword.get(opts, :lake_dir, "tmp/parquet-lake"))
    memory_limit = Keyword.get(opts, :memory_limit, "2GB")
    threads = Keyword.get(opts, :threads, 2)

    unless File.exists?(zip_path), do: Mix.raise("zip not found: #{zip_path}")

    {time_us, sha256} = :timer.tc(fn -> sha256_of(zip_path) end)
    Mix.shell().info("zip SHA-256: #{sha256} (computed in #{div(time_us, 1_000_000)}s)")

    out_dir = Path.join(lake_dir, sha256)
    success_marker = Path.join(out_dir, "_SUCCESS")

    if File.exists?(success_marker) do
      Mix.shell().info(
        "Already extracted for this checksum: #{out_dir} (no-op). Delete _SUCCESS to force."
      )
    else
      File.mkdir_p!(out_dir)
      tables = list_tsv_tables(zip_path)
      Mix.shell().info("#{length(tables)} tables to extract")

      # A handful of tables are genuinely 0 bytes in this export (no
      # header, no rows) -- e.g. FILER_TYPE_PERIODS_CD. `unzip -p` on
      # them, piped through `grep` with no input at all, makes `grep`
      # exit 1 (nothing matched because nothing arrived), which
      # `pipefail` turns into a false failure before any content-based
      # check runs. Checking the zip's own listed size up front sidesteps
      # that shell edge case entirely, rather than papering over a
      # nonzero exit status.
      {empty_tables, nonempty_tables} =
        Enum.split_with(tables, &(zip_entry_size(zip_path, &1) == 0))

      # Fixed TSVs can be gigabytes each (EXPN_CD ~3.2GB, RCPT_CD ~3.9GB
      # raw) -- never System.tmp_dir!() (shared, often tmpfs-backed and
      # quota-limited on this machine). Scratch lives next to the lake
      # dir, on real project disk.
      scratch = Path.join(Path.dirname(lake_dir), "extract-scratch")
      File.rm_rf!(scratch)
      File.mkdir_p!(scratch)

      empty_results =
        Enum.map(empty_tables, fn table -> %{table: table, ok?: true, seconds: 0.0, rows: 0} end)

      results =
        empty_results ++
          Enum.map(nonempty_tables, fn table ->
            extract_one_table(zip_path, table, out_dir, scratch, memory_limit, threads)
          end)

      File.rm_rf!(scratch)

      print_report(results)

      if Enum.all?(results, & &1.ok?) do
        File.write!(success_marker, "#{DateTime.utc_now()}\n")
        Mix.shell().info("All tables extracted. Marked #{success_marker}.")
      else
        Mix.raise("Some tables failed to extract -- see report above. Not writing _SUCCESS.")
      end
    end
  end

  defp sha256_of(path) do
    path
    |> File.stream!(2_000_000)
    |> Enum.reduce(:crypto.hash_init(:sha256), &:crypto.hash_update(&2, &1))
    |> :crypto.hash_final()
    |> Base.encode16(case: :lower)
  end

  defp list_tsv_tables(zip_path) do
    {out, 0} = System.cmd("unzip", ["-l", zip_path])

    Regex.scan(~r{CalAccess/DATA/([A-Za-z0-9_]+)\.TSV}, out)
    |> Enum.map(fn [_, name] -> name end)
    |> Enum.uniq()
    |> Enum.sort()
  end

  defp zip_entry_size(zip_path, table) do
    {out, 0} = System.cmd("unzip", ["-l", zip_path, "CalAccess/DATA/#{table}.TSV"])

    case Regex.run(~r/^\s*(\d+)\s/m, out) do
      [_, size] -> String.to_integer(size)
      nil -> -1
    end
  end

  defp extract_one_table(zip_path, table, out_dir, scratch, memory_limit, threads) do
    fixed_tsv = Path.join(scratch, "#{table}.tsv")
    parquet_out = Path.join(out_dir, "#{String.downcase(table)}.parquet")

    {time_us, status} =
      :timer.tc(fn ->
        # unzip -p streams the entry to stdout without writing the whole
        # zip's other members; the perl pass is the same bare-CR escape
        # calaccess.duckdb_ingest already proved correct, generalized to
        # any table instead of two hardcoded filenames.
        # A line with a literal NUL byte (0x00) is valid UTF-8 but
        # Postgres text/varchar columns can never store one. The main
        # Postgres ingest's parser.ex rejects such a line outright (it
        # never becomes a `loaded` row); replacing the byte instead of
        # dropping the whole line would change which rows count as
        # loaded, so this drops the line entirely -- same outcome, same
        # counting rule, not just an encoding fix. (162 RCPT_CD / 2
        # CVR_CAMPAIGN_DISCLOSURE_CD lines hit this; see
        # docs/duckdb-ingest-spike.md.)
        cmd = """
        set -o pipefail
        unzip -p #{shell_quote(zip_path)} #{shell_quote("CalAccess/DATA/#{table}.TSV")} \
          | perl -pe 'if (s/\\r\\n$//) { s/\\r/\\\\r/g; $_ .= "\\r\\n" } elsif (s/\\n$//) { s/\\r/\\\\r/g; $_ .= "\\n" }' \
          | grep -av -P '\\x00' \
          > #{shell_quote(fixed_tsv)}
        """

        {_out, status} = System.cmd("sh", ["-c", cmd], stderr_to_stdout: true)
        status
      end)

    {rows, duckdb_status} =
      if status == 0 do
        duckdb_to_parquet(fixed_tsv, parquet_out, memory_limit, threads)
      else
        {0, :error}
      end

    File.rm(fixed_tsv)

    %{
      table: table,
      ok?: status == 0 and duckdb_status == :ok,
      seconds: Float.round(time_us / 1_000_000, 1),
      rows: rows
    }
  end

  defp duckdb_to_parquet(fixed_tsv, parquet_out, memory_limit, threads) do
    sql = """
    SET memory_limit = '#{memory_limit}';
    SET threads = #{threads};
    COPY (
      SELECT * FROM read_csv(
        #{sql_quote(fixed_tsv)},
        delim = '\t', header = true, quote = '', escape = '',
        null_padding = true, all_varchar = true,
        ignore_errors = true, strict_mode = false
      )
    ) TO #{sql_quote(parquet_out)} (FORMAT PARQUET);
    .mode csv
    .headers off
    SELECT count(*) FROM read_parquet(#{sql_quote(parquet_out)});
    """

    tmp_script =
      Path.join(
        System.tmp_dir!(),
        "calaccess_extract_sql_#{System.unique_integer([:positive])}.sql"
      )

    File.write!(tmp_script, sql)

    {out, status} =
      System.cmd("sh", ["-c", "duckdb -no-agent < #{shell_quote(tmp_script)}"],
        stderr_to_stdout: true
      )

    File.rm(tmp_script)

    if status == 0 do
      rows =
        out
        |> String.split("\n")
        |> Enum.find_value(0, fn line ->
          case Integer.parse(String.trim(line)) do
            {n, ""} -> n
            _ -> nil
          end
        end)

      {rows, :ok}
    else
      Mix.shell().error(out)
      {0, :error}
    end
  end

  defp print_report(results) do
    total_seconds = Enum.sum(Enum.map(results, & &1.seconds))
    total_rows = Enum.sum(Enum.map(results, & &1.rows))

    Mix.shell().info("\n| table | seconds | rows | ok |")
    Mix.shell().info("|---|---|---|---|")

    for r <- Enum.sort_by(results, & &1.seconds, :desc) do
      Mix.shell().info("| #{r.table} | #{r.seconds} | #{r.rows} | #{r.ok?} |")
    end

    Mix.shell().info(
      "\nTotal: #{Float.round(total_seconds, 1)}s, #{total_rows} rows across #{length(results)} tables"
    )
  end

  defp shell_quote(value), do: "'" <> String.replace(value, "'", "'\\''") <> "'"

  defp sql_quote(value), do: "'" <> String.replace(value, "'", "''") <> "'"
end
