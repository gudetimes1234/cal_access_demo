defmodule CalAccess.Ingest.IngestRun do
  @moduledoc """
  Ecto schema for `ingest_runs`. No `timestamps/0`: `started_at` and
  `finished_at` are set explicitly by `CalAccess.Ingest.Runs`.
  """
  use Ecto.Schema

  schema "ingest_runs" do
    field :source_cycle, :string
    field :status, :string
    field :is_active, :boolean, default: false
    field :zip_sha256, :string
    field :started_at, :utc_datetime
    field :finished_at, :utc_datetime
    field :note, :string

    field :rcpt_rows_read, :integer, default: 0
    field :rcpt_rows_loaded, :integer, default: 0
    field :rcpt_rows_out_of_cycle, :integer, default: 0
    field :rcpt_rows_superseded, :integer, default: 0
    field :rcpt_rows_excluded_form_type, :integer, default: 0
    field :rcpt_rows_rejected, :integer, default: 0
    field :rcpt_memo_x_count, :integer, default: 0
    field :rcpt_memo_zero_count, :integer, default: 0
    field :rcpt_unmatched_496_in_period_count, :integer, default: 0
    field :rcpt_possible_duplicate_496_count, :integer, default: 0
    field :rcpt_orphan_no_cover_count, :integer, default: 0

    field :cvr_rows_read, :integer, default: 0
    field :cvr_rows_loaded, :integer, default: 0
    field :cvr_rows_not_needed, :integer, default: 0
    field :cvr_rows_superseded, :integer, default: 0
    field :cvr_rows_rejected, :integer, default: 0
  end
end
