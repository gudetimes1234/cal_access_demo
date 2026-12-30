defmodule CalAccess.Ingest.Tally do
  @moduledoc """
  An `Agent` holding the running `read`, `staged` and reject list for
  one file's COPY, updated from `Stream.map/2` callbacks that may run
  concurrently with the COPY itself (the sink consumes lazily).
  """

  use Agent

  def start_link(_opts \\ []) do
    Agent.start_link(fn -> %{read: 0, staged: 0, rejects: []} end)
  end

  @doc "Adds `read` lines processed, `staged` lines that will be COPYed, and any rejects."
  def add(tally, read, staged, rejects) do
    Agent.update(tally, fn state ->
      %{
        state
        | read: state.read + read,
          staged: state.staged + staged,
          rejects: Enum.reduce(rejects, state.rejects, &[&1 | &2])
      }
    end)
  end

  @doc "Returns `%{read:, staged:, rejects:}` with rejects in original line order."
  def result(tally) do
    Agent.get(tally, fn state -> %{state | rejects: Enum.reverse(state.rejects)} end)
  end

  def stop(tally), do: Agent.stop(tally)
end
