defmodule Mix.Tasks.Calaccess.BuildSection do
  @moduledoc """
  Builder's loop: rebuild ONE section's tables on top of a copy of the
  current full file, without re-running the gift classification.

      mix calaccess.build_section candidates
      CALACCESS_DB=tmp/sections/candidates.sqlite3 mix phx.server

  Reads `priv/sections/*_candidates/{schema,load,post}.sql`, copies
  priv/data/calaccess.sqlite3 to tmp/sections/candidates.sqlite3 and runs
  just those scripts against the Parquet lake the base file came from.
  Takes the same machine-wide build lock as the full build.
  """
  use Mix.Task

  @shortdoc "Rebuild one section's tables into tmp/sections/<name>.sqlite3"

  @impl true
  def run([name | rest]) do
    out = "tmp/sections/#{name}.sqlite3"
    Mix.Task.run("calaccess.build_sqlite", ["--only-sections", name, "--out", out | rest])
  end

  def run([]), do: Mix.raise("usage: mix calaccess.build_section <section name>")
end
