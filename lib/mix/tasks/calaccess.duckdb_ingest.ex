defmodule Mix.Tasks.Calaccess.DuckdbIngest do
  @moduledoc """
  DuckDB-based spike of the CalAccess ingest (see
  docs/duckdb-ingest-spike.md). Reads RCPT_CD.TSV and
  CVR_CAMPAIGN_DISCLOSURE_CD.TSV from the cached export zip, converts them
  to Parquet once, classifies with the SAME counting rules as
  `mix calaccess.ingest` (lib/cal_access/ingest/rules.ex,
  lib/cal_access/ingest/classify.ex), and writes only `loaded` rows into a
  NEW, separate Postgres database.

  This is a comparison spike, not a replacement: it never touches the
  main ingest's database, containers, or staging tables.

      mix calaccess.duckdb_ingest --zip /path/to/dbwebexport.zip --run-label my_run

  Options:

    * `--zip` - path to the cached export zip (required)
    * `--cycle` - election cycle, default "2023-2024"
    * `--run-label` - a label for this run in the new database's
      `ingest_runs`/`filings`/`contributions` tables (default: a
      timestamp-based label)
    * `--pg-dbname` - the NEW Postgres database name (default
      "cal_access_duckdb_spike" -- never cal_access_dev)
    * `--work-dir` - scratch directory for extracted/preprocessed TSVs,
      Parquet, and the DuckDB database file (default "tmp/duckdb-spike",
      inside this worktree, never /tmp)
    * `--skip-convert` - reuse the Parquet files already in `--work-dir`
      (skip extract/preprocess/convert; for a second run against the
      same staged data)
    * `--memory-limit` - DuckDB memory cap, default "2GB"
    * `--threads` - DuckDB thread cap, default 2

  Memory/thread caps are kept low on purpose: a concurrent Postgres
  ingest on the same machine must keep making progress.
  """
  use Mix.Task

  @requirements ["compile"]

  @shortdoc "DuckDB spike: TSV -> Parquet -> classify -> a separate Postgres DB"

  @expected_zip_sha256 "d87ea426b80fac09d0c85b8f0d4cfc93bbe74deb36b4b4afa43cf4deaaef541d"

  @switches [
    zip: :string,
    cycle: :string,
    run_label: :string,
    pg_dbname: :string,
    work_dir: :string,
    skip_convert: :boolean,
    memory_limit: :string,
    threads: :integer
  ]

  def run(args) do
    {opts, _rest} = OptionParser.parse!(args, strict: @switches)

    zip_path = Keyword.get(opts, :zip) || Mix.raise("--zip is required")
    cycle = Keyword.get(opts, :cycle, "2023-2024")
    pg_dbname = Keyword.get(opts, :pg_dbname, "cal_access_duckdb_spike")
    work_dir = Path.expand(Keyword.get(opts, :work_dir, "tmp/duckdb-spike"))
    skip_convert = Keyword.get(opts, :skip_convert, false)
    memory_limit = Keyword.get(opts, :memory_limit, "2GB")
    threads = Keyword.get(opts, :threads, 2)
    run_label = Keyword.get(opts, :run_label, "duckdb_spike_#{System.system_time(:second)}")

    unless File.exists?(zip_path), do: Mix.raise("zip not found: #{zip_path}")

    {from_date, to_date} = CalAccess.Ingest.Rules.cycle_range(cycle)

    zip_sha256 = sha256_of(zip_path)
    Mix.shell().info("zip SHA-256: #{zip_sha256}")

    if zip_sha256 != @expected_zip_sha256 do
      Mix.raise(
        "zip SHA-256 mismatch: expected #{@expected_zip_sha256}, got #{zip_sha256}. " <>
          "Not proceeding -- the cached zip may have changed."
      )
    end

    extract_dir = Path.join(work_dir, "extract")
    fixed_dir = Path.join(work_dir, "fixed")
    parquet_dir = Path.join(work_dir, "parquet")
    duckdb_dir = Path.join(work_dir, "duckdb")
    duckdb_file = Path.join(duckdb_dir, "spike.duckdb")

    rcpt_tsv = Path.join(fixed_dir, "RCPT_CD.TSV")
    cvr_tsv = Path.join(fixed_dir, "CVR_CAMPAIGN_DISCLOSURE_CD.TSV")

    unless skip_convert do
      Enum.each([extract_dir, fixed_dir, parquet_dir, duckdb_dir], &File.mkdir_p!/1)
      report_disk_space(work_dir)

      extract_step(zip_path, extract_dir)
      fix_embedded_cr_step(extract_dir, fixed_dir)

      duckdb!(
        duckdb_file,
        priv_sql("01_csv_to_parquet.sql"),
        %{
          "rcpt_tsv" => rcpt_tsv,
          "cvr_tsv" => cvr_tsv,
          "out_dir" => parquet_dir
        },
        memory_limit,
        threads,
        "convert TSV -> Parquet"
      )
    else
      Mix.shell().info("--skip-convert: reusing existing Parquet in #{parquet_dir}")
    end

    ensure_database!(pg_dbname)
    ensure_schema!(pg_dbname)

    pg_conninfo = "host=localhost port=5432 dbname=#{pg_dbname} user=postgres password=postgres"

    duckdb!(
      duckdb_file,
      [priv_sql("02_classify.sql"), priv_sql("03_load_postgres.sql")],
      %{
        "parquet_dir" => parquet_dir,
        "run_label" => run_label,
        "from_date" => Date.to_iso8601(from_date),
        "to_date" => Date.to_iso8601(to_date),
        "pg_conninfo" => pg_conninfo,
        "zip_sha256" => zip_sha256,
        "source_cycle" => cycle
      },
      memory_limit,
      threads,
      "classify + load into #{pg_dbname}"
    )

    print_summary(pg_dbname, run_label)
  end

  defp priv_sql(name), do: Application.app_dir(:cal_access, Path.join("priv/duckdb_ingest", name))

  defp sha256_of(path) do
    path
    |> File.stream!(2_000_000)
    |> Enum.reduce(:crypto.hash_init(:sha256), &:crypto.hash_update(&2, &1))
    |> :crypto.hash_final()
    |> Base.encode16(case: :lower)
  end

  defp report_disk_space(work_dir) do
    {out, 0} = System.cmd("df", ["-h", work_dir])
    Mix.shell().info("Disk space for #{work_dir}:\n#{out}")
  end

  defp extract_step(zip_path, extract_dir) do
    Mix.shell().info(
      "Extracting RCPT_CD.TSV and CVR_CAMPAIGN_DISCLOSURE_CD.TSV (read-only source zip)..."
    )

    {time_us, {out, status}} =
      :timer.tc(fn ->
        System.cmd(
          "unzip",
          [
            "-o",
            "-j",
            zip_path,
            "CalAccess/DATA/RCPT_CD.TSV",
            "CalAccess/DATA/CVR_CAMPAIGN_DISCLOSURE_CD.TSV",
            "-d",
            extract_dir
          ],
          stderr_to_stdout: true
        )
      end)

    if status != 0, do: Mix.raise("unzip failed: #{out}")
    Mix.shell().info("Extracted in #{div(time_us, 1_000_000)}s")
  end

  # The real TSVs sometimes have a literal lone CR (0x0D, not part of a
  # \r\n line terminator) inside a field -- e.g. a Windows-entered line
  # break saved as CR-only. DuckDB's CSV reader can misparse a bare CR as
  # a row break even when quote='' / escape=''. Escaping it to the
  # literal two characters "\r" here mirrors exactly what
  # lib/cal_access/ingest/parser.ex's copy_field/1 does for the Postgres
  # COPY payload, so both pipelines see the same logical rows.
  defp fix_embedded_cr_step(extract_dir, fixed_dir) do
    Mix.shell().info("Escaping embedded CR characters (not line terminators)...")

    for file <- ["RCPT_CD.TSV", "CVR_CAMPAIGN_DISCLOSURE_CD.TSV"] do
      {time_us, {_out, 0}} =
        :timer.tc(fn ->
          System.cmd(
            "perl",
            [
              "-pe",
              ~S"""
              if (s/\r\n$//) { s/\r/\\r/g; $_ .= "\r\n" } elsif (s/\n$//) { s/\r/\\r/g; $_ .= "\n" }
              """,
              Path.join(extract_dir, file)
            ],
            into: File.stream!(Path.join(fixed_dir, file))
          )
        end)

      Mix.shell().info("  #{file} in #{div(time_us, 1_000_000)}s")
    end
  end

  defp ensure_database!(dbname) do
    {out, _} =
      System.cmd(
        "psql",
        [
          "-h",
          "localhost",
          "-U",
          "postgres",
          "-d",
          "postgres",
          "-tAc",
          "SELECT 1 FROM pg_database WHERE datname='#{dbname}'"
        ],
        env: [{"PGPASSWORD", "postgres"}],
        stderr_to_stdout: true
      )

    if String.trim(out) != "1" do
      Mix.shell().info("Creating new database #{dbname} (never cal_access_dev)...")

      {_out, 0} =
        System.cmd(
          "psql",
          [
            "-h",
            "localhost",
            "-U",
            "postgres",
            "-d",
            "postgres",
            "-c",
            "CREATE DATABASE #{dbname}"
          ],
          env: [{"PGPASSWORD", "postgres"}],
          stderr_to_stdout: true
        )
    end
  end

  defp ensure_schema!(dbname) do
    schema_sql = priv_sql("00_schema.sql")

    {_out, 0} =
      System.cmd(
        "psql",
        ["-h", "localhost", "-U", "postgres", "-d", dbname, "-f", schema_sql],
        env: [{"PGPASSWORD", "postgres"}],
        stderr_to_stdout: true
      )
  end

  defp duckdb!(duckdb_file, sql_files, vars, memory_limit, threads, label) do
    reads = sql_files |> List.wrap() |> Enum.map_join("\n", &".read #{&1}")

    set_vars =
      Enum.map_join(vars, "\n", fn {k, v} -> "SET VARIABLE #{k} = #{sql_quote(v)};" end)

    script = """
    SET memory_limit = '#{memory_limit}';
    SET threads = #{threads};
    #{set_vars}
    #{reads}
    """

    Mix.shell().info(
      "Running DuckDB step: #{label} (memory_limit=#{memory_limit}, threads=#{threads})..."
    )

    tmp_script =
      Path.join(System.tmp_dir!(), "calaccess_duckdb_#{System.unique_integer([:positive])}.sql")

    File.write!(tmp_script, script)

    {time_us, {out, status}} =
      :timer.tc(fn ->
        # System.cmd has no stdin-piping option; duckdb's CLI reads its
        # script from stdin, so this shells out with redirection.
        System.cmd(
          "sh",
          ["-c", "duckdb -no-agent #{shell_quote(duckdb_file)} < #{shell_quote(tmp_script)}"],
          stderr_to_stdout: true
        )
      end)

    File.rm(tmp_script)

    Mix.shell().info(out)
    Mix.shell().info("#{label} took #{div(time_us, 1_000_000)}s")

    if status != 0, do: Mix.raise("DuckDB step failed: #{label}")
  end

  defp shell_quote(value), do: "'" <> String.replace(value, "'", "'\\''") <> "'"

  defp sql_quote(value), do: "'" <> String.replace(value, "'", "''") <> "'"

  defp print_summary(dbname, run_label) do
    {out, 0} =
      System.cmd(
        "psql",
        [
          "-h",
          "localhost",
          "-U",
          "postgres",
          "-d",
          dbname,
          "-c",
          "SELECT * FROM ingest_runs WHERE run_label = '#{run_label}'"
        ],
        env: [{"PGPASSWORD", "postgres"}],
        stderr_to_stdout: true
      )

    Mix.shell().info("\n=== ingest_runs summary for #{run_label} ===\n#{out}")
  end
end
