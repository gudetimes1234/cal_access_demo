defmodule CalAccess.Ingest do
  @moduledoc """
  Runs the full CalAccess ingest pipeline: download/extract, stage with
  COPY, resolve amendments and classify every row into exactly one
  bucket, check the invariants, load into `filings`/`contributions`,
  activate the run, and report.
  """

  require Logger

  alias CalAccess.Ingest.{Classify, Halt, Invariant, Load, Report, Rules, Runs, Source, Stage}
  alias CalAccess.Repo

  # Arbitrary constant: the advisory lock key held for the duration of a run.
  @advisory_lock_key 0x43414C41 - 0x30323737

  @doc """
  `opts` is a map with `:cycle` (required, "YYYY-YYYY"), and optional
  `:zip`, `:refresh`, `:cache_dir`.
  """
  def run(opts) do
    Repo.checkout(
      fn ->
        %{rows: [[got_lock?]]} =
          Repo.query!("SELECT pg_try_advisory_lock($1)", [@advisory_lock_key])

        unless got_lock? do
          running = Runs.find_running()

          raise(
            "another ingest is already running (could not acquire advisory lock)" <>
              case running do
                nil ->
                  " -- no \"running\" row found, but the lock is held; check for another process"

                r ->
                  " -- run #{r.id} started #{r.started_at} and is still active. Not starting another."
              end
          )
        end

        # Getting the lock cleanly proves no process holds any run open
        # right now, so any row still saying "running" is a crash, not a
        # live run -- clean it up before starting, so it never blocks a
        # future "which run is in the way" lookup forever.
        Runs.fail_stale_running_runs()

        try do
          do_run(opts)
        after
          Repo.query!("SELECT pg_advisory_unlock($1)", [@advisory_lock_key])
        end
      end,
      timeout: :infinity
    )
  end

  defp do_run(opts) do
    cycle = Map.fetch!(opts, :cycle)
    cache_dir = Map.get(opts, :cache_dir, default_cache_dir())
    cycle_range = Rules.cycle_range(cycle)

    source =
      Source.fetch(%{
        zip: Map.get(opts, :zip),
        refresh: Map.get(opts, :refresh, false),
        cache_dir: cache_dir
      })

    paths = Source.extract(source.zip_path, source.sha256, cache_dir)

    started_at = DateTime.utc_now() |> DateTime.truncate(:second)
    run = Runs.create(cycle, source.sha256, started_at)

    Runs.warn_about_leftover_staging(run.id)

    Logger.info(
      "calaccess ingest run #{run.id}: cycle=#{cycle} sha256=#{source.sha256} " <>
        "cache_hit=#{source.cache_hit?}"
    )

    try do
      run_steps(run, paths, cycle_range, cycle, source)
    rescue
      e in Halt ->
        Runs.mark(run, "halted")
        reraise e, __STACKTRACE__

      e ->
        Runs.mark(run, "failed")
        reraise e, __STACKTRACE__
    end
  end

  defp run_steps(run, paths, cycle_range, cycle, source) do
    Stage.check_header!(paths.rcpt, :rcpt)
    Stage.check_header!(paths.cvr, :cvr)

    rcpt_stage = Stage.copy_file(run.id, :rcpt, paths.rcpt)
    cvr_stage = Stage.copy_file(run.id, :cvr, paths.cvr)

    Classify.run(run.id, cycle_range)

    counts = Invariant.check!(run.id, rcpt_stage, cvr_stage)

    Load.run(run.id)

    report_data = Report.collect(run.id, counts)

    finished_at = DateTime.utc_now() |> DateTime.truncate(:second)
    run = Runs.complete(run, counts, finished_at)

    Stage.clear(run.id)

    Runs.activate(run.id)

    rerun = Runs.latest_matching_complete(run.id, source.sha256, cycle)

    Report.print(run, report_data, rerun)

    run
  end

  defp default_cache_dir do
    Application.get_env(:cal_access, __MODULE__)[:cache_dir]
  end
end
