defmodule Mix.Tasks.Calaccess.BuildSqlite do
  @moduledoc """
  One command from the CalAccess export zip to the SQLite file the app reads.

      mix calaccess.build_sqlite --zip /path/to/dbwebexport.zip

  Steps, each timed and printed:

    1. `mix calaccess.extract_tables` -- every table in the zip to Parquet,
       once per zip SHA-256 (a no-op when that checksum's `_SUCCESS` marker
       exists).
    2. sqlite3: create the empty schema (`priv/sqlite/schema.sql`).
    3. DuckDB: classify RCPT_CD/CVR_CAMPAIGN_DISCLOSURE_CD with the same
       rules as before (`priv/duckdb_ingest/02_classify.sql`, unchanged),
       then write the `loaded` rows, SMRY_CD totals and build metadata into
       the SQLite file (`03_load_sqlite.sql`).
    4. sqlite3: indexes, the FTS5 trigram name index, ANALYZE, VACUUM
       (`priv/sqlite/post.sql`).

  The file is built under a temporary name and renamed into place only when
  every step succeeded, so a half-built file never replaces a good one.

  ## Options

    * `--zip` (required) - path to dbwebexport.zip
    * `--out` - where to write the file, default `priv/data/calaccess.sqlite3`
      (git-ignored; the Docker image copies it in)
    * `--lake-dir` - Parquet lake base directory, default `tmp/parquet-lake`
    * `--cycle` - election cycle, default "2023-2024"
    * `--memory-limit` - DuckDB memory cap, default "2GB"
    * `--threads` - DuckDB thread cap, default 2
  """
  use Mix.Task

  @shortdoc "Build the read-only SQLite datastore from the CalAccess export zip"

  @switches [
    zip: :string,
    out: :string,
    lake_dir: :string,
    cycle: :string,
    memory_limit: :string,
    threads: :integer,
    only_sections: :string,
    base: :string
  ]

  @sections_dir "priv/sections"
  # Machine-wide (not per worktree): one data build at a time on this machine.
  @lock_path Path.join(System.tmp_dir!(), "calaccess-build.lock")

  @impl true
  def run(args) do
    {opts, _rest} = OptionParser.parse!(args, strict: @switches)

    with_build_lock(fn ->
      if Keyword.has_key?(opts, :only_sections),
        do: run_sections_only(opts),
        else: run_full(opts)
    end)
  end

  # One data build at a time on this machine: a second `mix calaccess.build_*`
  # refuses to start while another is running (three at once is what made
  # the old pipeline slow).
  defp with_build_lock(fun) do
    File.mkdir_p!(Path.dirname(@lock_path))

    case File.read(@lock_path) do
      {:ok, pid} ->
        {out, _} =
          System.cmd("sh", ["-c", "kill -0 #{String.trim(pid)} 2>/dev/null && echo alive"])

        if String.contains?(out, "alive"),
          do:
            Mix.raise(
              "another data build is running (OS pid #{String.trim(pid)}); wait for it, never run two at once"
            )

      _ ->
        :ok
    end

    File.write!(@lock_path, to_string(System.pid()))

    try do
      fun.()
    after
      File.rm(@lock_path)
    end
  end

  # Section-only rebuild for builders: copy an existing full file, drop and
  # rebuild just the named sections' tables from the Parquet lake the base
  # file was built from. Never re-runs the gift classification.
  defp run_sections_only(opts) do
    names = opts |> Keyword.fetch!(:only_sections) |> String.split(",", trim: true)
    base = Path.expand(Keyword.get(opts, :base, "priv/data/calaccess.sqlite3"))

    out_path =
      Path.expand(Keyword.get(opts, :out) || Mix.raise("--out is required with --only-sections"))

    lake_dir = Path.expand(Keyword.get(opts, :lake_dir, "tmp/parquet-lake"))
    memory_limit = Keyword.get(opts, :memory_limit, "2GB")
    threads = Keyword.get(opts, :threads, 2)
    cycle = Keyword.get(opts, :cycle, "2023-2024")
    {from_date, to_date} = CalAccess.Ingest.Rules.cycle_range(cycle)

    unless File.exists?(base), do: Mix.raise("base file not found: #{base}")
    if Path.expand(base) == out_path, do: Mix.raise("--out must differ from --base")

    sections = Enum.map(names, &section!/1)

    {sha_out, 0} = System.cmd("sqlite3", [base, "SELECT value FROM meta WHERE key='zip_sha256';"])
    sha256 = String.trim(sha_out)
    parquet_dir = Path.join(lake_dir, sha256)

    unless File.exists?(Path.join(parquet_dir, "_SUCCESS")),
      do: Mix.raise("Parquet lake missing: #{parquet_dir}")

    tmp_path = out_path <> ".building"
    File.mkdir_p!(Path.dirname(out_path))
    File.rm(tmp_path)
    Mix.shell().info("copying #{base} -> #{tmp_path}")
    File.cp!(base, tmp_path)

    timings = []

    {t, _} =
      timed(fn -> Enum.each(sections, &sqlite3!(tmp_path, &1.schema, "schema #{&1.name}")) end)

    timings = timings ++ [{"section schemas", t}]

    vars = %{
      "parquet_dir" => parquet_dir,
      "sections_dir" => Path.expand(@sections_dir),
      "sqlite_path" => tmp_path,
      "from_date" => Date.to_iso8601(from_date),
      "to_date" => Date.to_iso8601(to_date),
      "run_label" => "section_#{System.system_time(:second)}",
      "source_cycle" => cycle
    }

    loads = Enum.map(sections, & &1.load)

    {t, _} =
      timed(fn ->
        duckdb!(
          [priv("duckdb_ingest/00_macros.sql"), priv("duckdb_ingest/01_attach.sql") | loads],
          vars,
          memory_limit,
          threads
        )
      end)

    timings = timings ++ [{"DuckDB section loads", t}]

    {t, _} =
      timed(fn ->
        for sec <- sections, sec.post, do: sqlite3!(tmp_path, sec.post, "post #{sec.name}")
        sqlite3_sql!(tmp_path, "ANALYZE;", "analyze")
      end)

    timings = timings ++ [{"section indexes", t}]

    File.rename!(tmp_path, out_path)
    report(timings, out_path, Enum.map(sections, & &1.name))
  end

  @doc false
  def section!(name) do
    dir =
      case Path.wildcard(Path.join(@sections_dir, "*_#{name}")) ++
             Path.wildcard(Path.join(@sections_dir, name)) do
        [d | _] -> d
        [] -> Mix.raise("no section named #{name} under #{@sections_dir}")
      end

    %{
      name: Path.basename(dir),
      schema: Path.join(dir, "schema.sql"),
      load: Path.join(dir, "load.sql"),
      post: optional(Path.join(dir, "post.sql")),
      fixture: optional(Path.join(dir, "fixture.sql"))
    }
  end

  @doc false
  def all_sections do
    @sections_dir
    |> Path.join("*")
    |> Path.wildcard()
    |> Enum.filter(&File.dir?/1)
    |> Enum.sort()
    |> Enum.map(&section!(Path.basename(&1)))
  end

  defp optional(path), do: if(File.exists?(path), do: path)

  defp run_full(opts) do
    zip_path = Keyword.get(opts, :zip) || Mix.raise("--zip is required")
    out_path = Path.expand(Keyword.get(opts, :out, "priv/data/calaccess.sqlite3"))
    lake_dir = Path.expand(Keyword.get(opts, :lake_dir, "tmp/parquet-lake"))
    cycle = Keyword.get(opts, :cycle, "2023-2024")
    memory_limit = Keyword.get(opts, :memory_limit, "2GB")
    threads = Keyword.get(opts, :threads, 2)

    unless File.exists?(zip_path), do: Mix.raise("zip not found: #{zip_path}")

    for bin <- ["duckdb", "sqlite3"], is_nil(System.find_executable(bin)) do
      Mix.raise("#{bin} not found on PATH -- install it (see README)")
    end

    {from_date, to_date} = CalAccess.Ingest.Rules.cycle_range(cycle)

    timings = []

    {t, sha256} = timed(fn -> sha256_of(zip_path) end)
    Mix.shell().info("zip SHA-256: #{sha256}")
    timings = timings ++ [{"sha256", t}]

    {t, export_generated_at} = timed(fn -> export_generated_at(zip_path) end)
    Mix.shell().info("export generated at (zip's own file dates): #{export_generated_at}")
    timings = timings ++ [{"read zip's internal file dates", t}]

    {t, _} =
      timed(fn ->
        Mix.Task.run("calaccess.extract_tables", [
          "--zip",
          zip_path,
          "--lake-dir",
          lake_dir,
          "--memory-limit",
          memory_limit,
          "--threads",
          to_string(threads)
        ])
      end)

    timings = timings ++ [{"extract zip -> Parquet (all tables, cached by checksum)", t}]

    parquet_dir = Path.join(lake_dir, sha256)
    tmp_path = out_path <> ".building"
    File.mkdir_p!(Path.dirname(out_path))
    File.rm(tmp_path)

    sections = all_sections()

    {t, _} =
      timed(fn ->
        sqlite3!(tmp_path, priv("sqlite/schema.sql"), "create schema")
        Enum.each(sections, &sqlite3!(tmp_path, &1.schema, "schema #{&1.name}"))
      end)

    timings = timings ++ [{"sqlite schema (core + #{length(sections)} sections)", t}]

    run_label = "sqlite_#{System.system_time(:second)}"

    {t, _} =
      timed(fn ->
        duckdb!(
          [priv("duckdb_ingest/02_classify.sql"), priv("duckdb_ingest/03_load_sqlite.sql")] ++
            Enum.map(sections, & &1.load),
          %{
            "parquet_dir" => parquet_dir,
            "sections_dir" => Path.expand(@sections_dir),
            "run_label" => run_label,
            "from_date" => Date.to_iso8601(from_date),
            "to_date" => Date.to_iso8601(to_date),
            "sqlite_path" => tmp_path,
            "zip_sha256" => sha256,
            "source_cycle" => cycle,
            "export_generated_at" => export_generated_at,
            "built_at" =>
              DateTime.utc_now() |> DateTime.truncate(:second) |> DateTime.to_iso8601()
          },
          memory_limit,
          threads
        )
      end)

    timings = timings ++ [{"DuckDB classify + sections + write SQLite tables", t}]

    {t, _} =
      timed(fn ->
        for sec <- sections, sec.post, do: sqlite3!(tmp_path, sec.post, "post #{sec.name}")
        sqlite3!(tmp_path, priv("sqlite/post.sql"), "indexes + FTS5 + VACUUM")
      end)

    timings = timings ++ [{"sqlite indexes + FTS5 trigram + VACUUM", t}]

    File.rename!(tmp_path, out_path)
    report(timings, out_path, Enum.map(sections, & &1.name))
  end

  defp report(timings, out_path, section_names) do
    Mix.shell().info("\n== Build report ==")

    Enum.each(timings, fn {label, s} ->
      Mix.shell().info(String.pad_trailing(label, 60) <> String.pad_leading("#{s}s", 8))
    end)

    total = timings |> Enum.map(&elem(&1, 1)) |> Enum.sum() |> Float.round(1)
    Mix.shell().info(String.pad_trailing("TOTAL", 60) <> String.pad_leading("#{total}s", 8))

    {out, 0} =
      System.cmd("sqlite3", [
        out_path,
        "SELECT key || '=' || value FROM meta ORDER BY key;",
        "SELECT 'contributions=' || count(*) FROM contributions;",
        "SELECT 'filings=' || count(*) FROM filings;",
        "SELECT 'filing_totals=' || count(*) FROM filing_totals;",
        "SELECT 'loaded_total_dollars=' || printf('%.2f', sum(amount_cents) / 100.0) FROM contributions;"
      ])

    Mix.shell().info("\n== #{out_path} ==\n" <> out)

    {tables, 0} =
      System.cmd("sqlite3", [
        out_path,
        "SELECT name FROM sqlite_master WHERE type='table' AND name NOT LIKE 'sqlite_%' AND name NOT LIKE '%_fts%' ORDER BY name;"
      ])

    for t <- String.split(tables, "\n", trim: true) do
      {n, 0} = System.cmd("sqlite3", [out_path, "SELECT count(*) FROM #{t};"])
      Mix.shell().info("  #{String.pad_trailing(t, 28)} #{String.trim(n)} rows")
    end

    Mix.shell().info("sections: #{Enum.join(section_names, ", ")}")
    %{size: bytes} = File.stat!(out_path)
    Mix.shell().info("file size: #{Float.round(bytes / 1_048_576, 1)} MB")
  end

  defp sqlite3_sql!(db_path, sql, label) do
    {out, status} = System.cmd("sqlite3", [db_path, sql], stderr_to_stdout: true)
    if status != 0, do: Mix.raise("sqlite3 step failed: #{label}\n#{out}")
  end

  defp timed(fun) do
    {us, result} = :timer.tc(fun)
    {Float.round(us / 1_000_000, 1), result}
  end

  defp priv(rel), do: Application.app_dir(:cal_access, Path.join("priv", rel))

  defp sqlite3!(db_path, sql_file, label) do
    Mix.shell().info("sqlite3: #{label}...")

    {out, status} =
      System.cmd("sh", ["-c", "sqlite3 #{shell_quote(db_path)} < #{shell_quote(sql_file)}"],
        stderr_to_stdout: true
      )

    if out != "", do: Mix.shell().info(out)
    if status != 0, do: Mix.raise("sqlite3 step failed: #{label}")
  end

  defp duckdb!(sql_files, vars, memory_limit, threads) do
    set_vars = Enum.map_join(vars, "\n", fn {k, v} -> "SET VARIABLE #{k} = #{sql_quote(v)};" end)
    reads = Enum.map_join(sql_files, "\n", &".read #{&1}")

    script = """
    SET memory_limit = '#{memory_limit}';
    SET threads = #{threads};
    #{set_vars}
    #{reads}
    """

    Mix.shell().info(
      "DuckDB: classify + load (memory_limit=#{memory_limit}, threads=#{threads})..."
    )

    tmp_script =
      Path.join(
        System.tmp_dir!(),
        "calaccess_build_sqlite_#{System.unique_integer([:positive])}.sql"
      )

    File.write!(tmp_script, script)

    # DuckDB's CLI reads the script from stdin; System.cmd cannot pipe
    # stdin, so shell out with a redirect. In-memory database: everything
    # lives in TEMP tables and the attached SQLite file.
    {out, status} =
      System.cmd("sh", ["-c", "duckdb -no-agent < #{shell_quote(tmp_script)}"],
        stderr_to_stdout: true
      )

    File.rm(tmp_script)
    Mix.shell().info(out)
    if status != 0, do: Mix.raise("DuckDB step failed")
  end

  @doc false
  # The state's own export date: the newest mtime among the zip's
  # entries. CAL-ACCESS writes every table in one run (DATA/*.TSV all
  # carry that run's timestamp, confirmed on the 2026-12-29 export: every
  # .TSV has that day's date), so the single newest file date is the day
  # the export was generated -- not any date found inside the data, which
  # can lag behind it by however long a filing takes to get processed.
  def export_generated_at(zip_path) do
    {:ok, entries} = :zip.table(String.to_charlist(zip_path))

    entries
    |> Enum.flat_map(fn
      {:zip_file, _name, info, _comment, _offset, _comp_size} -> [elem(info, 5)]
      _ -> []
    end)
    |> Enum.max()
    |> then(fn {{y, m, d}, _time} -> Date.new!(y, m, d) end)
    |> Date.to_iso8601()
  end

  defp sha256_of(path) do
    path
    |> File.stream!(1024 * 1024)
    |> Enum.reduce(:crypto.hash_init(:sha256), &:crypto.hash_update(&2, &1))
    |> :crypto.hash_final()
    |> Base.encode16(case: :lower)
  end

  defp shell_quote(value), do: "'" <> String.replace(value, "'", "'\\''") <> "'"
  defp sql_quote(value), do: "'" <> String.replace(value, "'", "''") <> "'"
end
