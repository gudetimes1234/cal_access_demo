defmodule CalAccess.Repo.Migrations.CreateFinalTables do
  use Ecto.Migration

  def change do
    create table(:ingest_runs) do
      add :source_cycle, :string
      add :status, :string
      add :is_active, :boolean, default: false, null: false
      add :zip_sha256, :string
      add :started_at, :utc_datetime
      add :finished_at, :utc_datetime

      add :rcpt_rows_read, :integer, default: 0, null: false
      add :rcpt_rows_loaded, :integer, default: 0, null: false
      add :rcpt_rows_out_of_cycle, :integer, default: 0, null: false
      add :rcpt_rows_superseded, :integer, default: 0, null: false
      add :rcpt_rows_excluded_form_type, :integer, default: 0, null: false
      add :rcpt_rows_rejected, :integer, default: 0, null: false
      add :rcpt_memo_x_count, :integer, default: 0, null: false
      add :rcpt_memo_zero_count, :integer, default: 0, null: false
      add :rcpt_unmatched_496_in_period_count, :integer, default: 0, null: false
      add :rcpt_possible_duplicate_496_count, :integer, default: 0, null: false
      add :rcpt_orphan_no_cover_count, :integer, default: 0, null: false

      add :cvr_rows_read, :integer, default: 0, null: false
      add :cvr_rows_loaded, :integer, default: 0, null: false
      add :cvr_rows_not_needed, :integer, default: 0, null: false
      add :cvr_rows_superseded, :integer, default: 0, null: false
      add :cvr_rows_rejected, :integer, default: 0, null: false
    end

    create table(:filings) do
      add :ingest_run_id, :bigint, null: false
      add :filing_id, :string, null: false
      add :amend_id, :integer, null: false
      add :filer_id, :string
      add :filer_naml, :string
      add :form_type, :string
      add :rpt_date, :date
      add :from_date, :date
      add :thru_date, :date
      add :elect_date, :date
    end

    create unique_index(:filings, [:ingest_run_id, :filing_id])

    create table(:contributions) do
      add :ingest_run_id, :bigint, null: false
      add :filing_id, :string, null: false
      add :amend_id, :integer, null: false
      add :line_item, :string, null: false
      add :tran_id, :string
      add :ctrib_naml, :string
      add :ctrib_namf, :string
      add :ctrib_city, :string
      add :ctrib_st, :string
      add :ctrib_emp, :string
      add :ctrib_occ, :string
      add :form_type, :string, null: false
      add :memo_code, :string
      add :tran_type, :string
      add :entity_cd, :string
      add :rcpt_date, :date, null: false
      add :amount, :decimal, null: false
      add :unmatched_496_in_period, :boolean, default: false, null: false
      add :possible_duplicate_496, :boolean, default: false, null: false
      add :has_no_cover_page, :boolean, default: false, null: false
    end

    create unique_index(:contributions, [
             :ingest_run_id,
             :filing_id,
             :amend_id,
             :form_type,
             :line_item
           ])

    create table(:rejected_rows) do
      add :ingest_run_id, :bigint, null: false
      add :source_file, :string, null: false
      add :line_number, :integer, null: false
      add :column_name, :string
      add :reason, :text, null: false
    end
  end
end
