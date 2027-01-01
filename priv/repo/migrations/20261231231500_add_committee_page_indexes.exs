defmodule CalAccess.Repo.Migrations.AddCommitteePageIndexes do
  use Ecto.Migration

  # The committee page joins contributions -> filings by filing_id, then
  # filters filings by filer_id -- neither column was indexed before (the
  # only indexes on these tables support donor search's own query shape).
  # Both tables are small (contributions ~1.1M rows, filings ~9.4K in the
  # active run), so this is a quick build, not a long-running one.
  def change do
    create index(:contributions, [:filing_id])
    create index(:filings, [:ingest_run_id, :filer_id])
  end
end
