defmodule CalAccess.Ingest.Runs do
  @moduledoc """
  Creating the `ingest_runs` row, writing counts/status back to it, the
  activate transaction, and warning about leftover staging from halted
  runs.
  """

  require Logger
  alias CalAccess.Ingest.IngestRun
  alias CalAccess.Repo

  @doc "Creates a new run row with status 'running' and returns the struct (with its id)."
  def create(cycle, sha256, started_at) do
    %IngestRun{}
    |> Ecto.Changeset.change(%{
      source_cycle: cycle,
      status: "running",
      is_active: false,
      zip_sha256: sha256,
      started_at: started_at
    })
    |> Repo.insert!()
  end

  @doc "Marks the run's status (e.g. \"halted\" or \"failed\"), optionally merging partial counts."
  def mark(run, status, counts \\ %{}) do
    run
    |> Ecto.Changeset.change(Map.merge(counts, %{status: status}))
    |> Repo.update!()
  end

  @doc "Marks the run complete with its final counts and finished_at."
  def complete(run, counts, finished_at) do
    run
    |> Ecto.Changeset.change(Map.merge(counts, %{status: "complete", finished_at: finished_at}))
    |> Repo.update!()
  end

  @doc """
  Makes `run_id` the one active run: deactivates any other active run,
  then activates this one, inside a transaction holding a table lock.
  Requires the run's status to already be `"complete"`.
  """
  def activate(run_id) do
    Repo.transact(fn ->
      Repo.query!("LOCK TABLE ingest_runs IN SHARE ROW EXCLUSIVE MODE")
      Repo.query!("UPDATE ingest_runs SET is_active = false WHERE is_active AND id <> $1", [run_id])

      %{num_rows: 1} =
        Repo.query!(
          "UPDATE ingest_runs SET is_active = true WHERE id = $1 AND status = 'complete'",
          [run_id]
        )

      {:ok, run_id}
    end)
  end

  @doc """
  Logs a warning if staging tables hold rows left over from previous
  halted/failed runs. Those rows are never auto-deleted.
  """
  def warn_about_leftover_staging(current_run_id) do
    for table <- ~w(stg_rcpt stg_cvr stg_rcpt_class stg_cvr_class) do
      %{rows: [[count]]} =
        Repo.query!("SELECT count(*) FROM #{table} WHERE ingest_run_id <> $1", [current_run_id])

      if count > 0 do
        Logger.warning(
          "calaccess ingest: #{table} holds #{count} rows from a previous run " <>
            "that was not cleared (likely halted or failed). Kept for inspection."
        )
      end
    end

    :ok
  end

  @doc """
  Finds the latest other `complete` run with the same zip_sha256 and
  source_cycle, for the rerun comparison. Returns nil if none.
  """
  def latest_matching_complete(run_id, sha256, cycle) do
    import Ecto.Query

    IngestRun
    |> where([r], r.id != ^run_id)
    |> where([r], r.status == "complete")
    |> where([r], r.zip_sha256 == ^sha256)
    |> where([r], r.source_cycle == ^cycle)
    |> order_by([r], desc: r.finished_at)
    |> limit(1)
    |> Repo.one()
  end
end
