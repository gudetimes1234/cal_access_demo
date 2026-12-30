defmodule Mix.Tasks.Calaccess.Ingest do
  @moduledoc """
  Streams the CalAccess zip into staging with COPY, settles each
  filing's winning amendment, classifies every row into exactly one
  bucket, loads `filings`/`contributions`, and activates the run.

      mix calaccess.ingest --cycle 2023-2024
      mix calaccess.ingest --cycle 2023-2024 --zip /path/to/dbwebexport.zip
      mix calaccess.ingest --cycle 2023-2024 --refresh
      mix calaccess.ingest --cycle 2023-2024 --cache-dir tmp/calaccess
  """
  use Mix.Task

  @requirements ["app.start"]

  @shortdoc "Ingests a CalAccess export zip into the donor-search database"

  @switches [cycle: :string, refresh: :boolean, zip: :string, cache_dir: :string]

  def run(args) do
    {opts, _rest} = OptionParser.parse!(args, strict: @switches)

    cycle = Keyword.get(opts, :cycle) || Mix.raise("--cycle is required, e.g. --cycle 2023-2024")

    run_opts =
      %{cycle: cycle}
      |> maybe_put(:zip, Keyword.get(opts, :zip))
      |> maybe_put(:refresh, Keyword.get(opts, :refresh))
      |> maybe_put(:cache_dir, Keyword.get(opts, :cache_dir))

    case CalAccess.Ingest.run(run_opts) do
      %CalAccess.Ingest.IngestRun{} ->
        :ok

      other ->
        Mix.shell().info(inspect(other))
    end
  rescue
    e in CalAccess.Ingest.Halt ->
      IO.puts(:stderr, e.report)
      exit({:shutdown, 1})
  end

  defp maybe_put(map, _key, nil), do: map
  defp maybe_put(map, key, value), do: Map.put(map, key, value)
end
