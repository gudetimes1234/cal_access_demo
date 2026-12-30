defmodule CalAccess.Repo.Migrations.CreateSearchIndex do
  use Ecto.Migration

  def up do
    execute "CREATE EXTENSION IF NOT EXISTS pg_trgm"

    execute """
    CREATE INDEX contributions_ctrib_naml_trgm_idx
    ON contributions USING gin (lower(ctrib_naml) gin_trgm_ops)
    """

    execute """
    CREATE INDEX contributions_ctrib_namf_trgm_idx
    ON contributions USING gin (lower(ctrib_namf) gin_trgm_ops)
    """

    create index(:contributions, [:ctrib_naml, :ctrib_namf])
  end

  def down do
    drop_if_exists index(:contributions, [:ctrib_naml, :ctrib_namf])
    execute "DROP INDEX IF EXISTS contributions_ctrib_namf_trgm_idx"
    execute "DROP INDEX IF EXISTS contributions_ctrib_naml_trgm_idx"
  end
end
