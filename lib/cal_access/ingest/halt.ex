defmodule CalAccess.Ingest.Halt do
  @moduledoc """
  Raised whenever the ingest pipeline finds something it must stop and
  show rather than silently work around: an unbalanced row count, a
  duplicate cover page, a collision, or any row with no bucket.

  `report` is a plain string, already formatted for printing — see the
  design doc's "INGEST HALTED" example.
  """
  defexception [:message, :report]

  @impl true
  def exception(opts) do
    report = Keyword.fetch!(opts, :report)
    message = Keyword.get(opts, :message, report)
    %__MODULE__{message: message, report: report}
  end
end
