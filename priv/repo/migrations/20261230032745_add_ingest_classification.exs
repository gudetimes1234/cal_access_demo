defmodule CalAccess.Repo.Migrations.AddIngestClassification do
  use Ecto.Migration

  def up do
    alter table(:stg_rcpt) do
      add :line_number, :integer, null: false, default: 0
    end

    alter table(:stg_cvr) do
      add :line_number, :integer, null: false, default: 0
    end

    execute "ALTER TABLE stg_rcpt ALTER COLUMN line_number DROP DEFAULT"
    execute "ALTER TABLE stg_cvr ALTER COLUMN line_number DROP DEFAULT"

    execute "ALTER TABLE stg_rcpt SET UNLOGGED"
    execute "ALTER TABLE stg_cvr SET UNLOGGED"

    create table(:stg_rcpt_class) do
      add :ingest_run_id, :bigint, null: false
      add :stg_id, :bigint, null: false

      add :filing_id, :text, null: false
      add :amend_id, :integer, null: false
      add :form_type, :text
      add :memo_code, :text
      add :filer_id, :text

      add :rcpt_date, :date
      add :amount, :numeric
      add :name_key, :text

      add :bucket, :text

      add :reject_column, :text
      add :reject_reason, :text

      add :unmatched_496_in_period, :boolean, null: false, default: false
      add :possible_duplicate_496, :boolean, null: false, default: false
      add :has_no_cover_page, :boolean, null: false, default: false
    end

    execute "ALTER TABLE stg_rcpt_class SET UNLOGGED"

    create unique_index(:stg_rcpt_class, [:stg_id])
    create index(:stg_rcpt_class, [:ingest_run_id, :bucket])

    create table(:stg_cvr_class) do
      add :ingest_run_id, :bigint, null: false
      add :stg_id, :bigint, null: false

      add :filing_id, :text, null: false
      add :amend_id, :integer, null: false

      add :bucket, :text
    end

    execute "ALTER TABLE stg_cvr_class SET UNLOGGED"

    create unique_index(:stg_cvr_class, [:stg_id])
    create index(:stg_cvr_class, [:ingest_run_id, :bucket])

    create unique_index(:ingest_runs, [:is_active],
             where: "is_active",
             name: :ingest_runs_one_active
           )

    execute ~S"""
    CREATE FUNCTION calaccess_parse_date(s text) RETURNS date LANGUAGE sql STABLE PARALLEL SAFE AS $$
      SELECT CASE WHEN m IS NOT NULL
                   AND pg_input_is_valid(m[3]||'-'||lpad(m[1],2,'0')||'-'||lpad(m[2],2,'0'), 'date')
             THEN (m[3]||'-'||lpad(m[1],2,'0')||'-'||lpad(m[2],2,'0'))::date END
      FROM (SELECT regexp_match(s, '^\s*(\d{1,2})/(\d{1,2})/(\d{4})(?:\s|$)') AS m) t
    $$;
    """

    execute ~S"""
    CREATE FUNCTION calaccess_parse_amount(s text) RETURNS numeric LANGUAGE sql IMMUTABLE PARALLEL SAFE AS $$
      SELECT CASE WHEN btrim(s) ~ '^-?(\d+\.?\d*|\.\d+)$' THEN btrim(s)::numeric END
    $$;
    """
  end

  def down do
    execute "DROP FUNCTION IF EXISTS calaccess_parse_amount(text)"
    execute "DROP FUNCTION IF EXISTS calaccess_parse_date(text)"

    drop_if_exists unique_index(:ingest_runs, [:is_active], name: :ingest_runs_one_active)

    drop table(:stg_cvr_class)
    drop table(:stg_rcpt_class)

    execute "ALTER TABLE stg_cvr SET LOGGED"
    execute "ALTER TABLE stg_rcpt SET LOGGED"

    alter table(:stg_cvr) do
      remove :line_number
    end

    alter table(:stg_rcpt) do
      remove :line_number
    end
  end
end
