defmodule CalAccessWeb.BallotMeasuresLive do
  use CalAccessWeb, :live_view

  alias CalAccess.BallotMeasures

  @impl true
  def mount(_params, _session, socket) do
    {:ok, socket |> assign(:noindex, true) |> load()}
  end

  defp load(socket) do
    assign(socket,
      groups: BallotMeasures.grouped(),
      other: BallotMeasures.other(),
      counts: BallotMeasures.counts(),
      failed: false
    )
  rescue
    e ->
      require Logger
      Logger.error("ballot measures failed: #{Exception.message(e)}")
      assign(socket, groups: [], other: [], counts: nil, failed: true)
  end

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash}>
      <div class="max-w-3xl mx-auto py-8 space-y-8" id="ballot-measures-page">
        <div>
          <h1 class="text-2xl font-semibold">Ballot measures</h1>
          <div class="text-sm opacity-70">
            What each committee wrote on its own cover page about the measure it was formed for or
            against, 2023-2024 cycle. Not yet checked against official filings. Measures are grouped
            only when the number, the place and the election all clearly match; everything else is
            listed exactly as written below. No money is totalled per measure: one committee can work
            on several, so adding them up would count money twice.
          </div>
        </div>

        <div :if={@failed} class="alert alert-error text-sm" id="ballot-measures-error">
          This page did not load. Reload to try again.
        </div>

        <div :if={@counts} class="text-sm opacity-70" id="ballot-measures-counts">
          {@counts.groups} grouped measures · {@counts.other} listed as written · {@counts.hard_to_decide} marked for a human to look at
        </div>

        <section :if={@groups != []} class="space-y-4" id="ballot-measures-grouped">
          <h2 class="text-lg font-semibold">Grouped measures</h2>
          <div
            :for={g <- @groups}
            class="border rounded p-3 space-y-2"
            id={"measure-" <> String.replace(g.key, ~r/[^A-Za-z0-9]/, "-")}
          >
            <div class="font-medium">
              Measure {g.number} · {g.place} · election {g.election}
            </div>
            <ul class="text-sm space-y-1">
              <li :for={c <- g.committees}>
                <.link navigate={~p"/committees/#{c.filer_id}"} class="link">{c.name}</.link>
                — {c.stance}
                <span :if={c.name_as_written} class="opacity-70">· wrote: “{c.name_as_written}”</span>
              </li>
            </ul>
          </div>
        </section>

        <section class="space-y-3" id="ballot-measures-other">
          <h2 class="text-lg font-semibold">Other measures, as written</h2>
          <div :if={@other == [] && !@failed} class="text-sm opacity-70">None.</div>
          <ul class="text-sm space-y-2">
            <li :for={o <- @other} class="border-b pb-2">
              <div>
                <span :if={o.number}>No. {o.number} · </span>
                <span :if={o.name_as_written}>“{o.name_as_written}”</span>
                <span :if={!o.name_as_written} class="opacity-70">(no name given)</span>
                <span :if={o.place}> · {o.place}</span>
                <span :if={o.election}> · election {o.election}</span>
                <span :if={!o.election} class="opacity-70"> · election not given</span>
              </div>
              <div>
                <.link navigate={~p"/committees/#{o.filer_id}"} class="link">{o.name}</.link>
                — {o.stance}
                <span :if={o.hard_to_decide} class="opacity-70">· {o.hard_to_decide}</span>
              </div>
            </li>
          </ul>
        </section>
      </div>
    </Layouts.app>
    """
  end
end
