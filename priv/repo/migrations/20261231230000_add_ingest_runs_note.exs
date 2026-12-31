defmodule CalAccess.Repo.Migrations.AddIngestRunsNote do
  use Ecto.Migration

  # Additive, nullable column on a small table (ingest_runs) -- a
  # metadata-only ALTER (no rewrite, no lock contention with
  # filings/contributions). Never touches run 6's existing values.
  def change do
    alter table(:ingest_runs) do
      add :note, :text
    end
  end
end
