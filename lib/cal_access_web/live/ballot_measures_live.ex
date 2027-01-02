defmodule CalAccessWeb.BallotMeasuresLive do
  use CalAccessWeb, :live_view

  alias CalAccess.BallotMeasures
  import CalAccessWeb.Format, only: [money: 1, plural: 2, shorten: 1]

  @impl true
  def mount(_params, _session, socket) do
    {:ok, assign(socket, :noindex, true)}
  end

  @impl true
  def handle_params(params, _uri, socket) do
    case socket.assigns.live_action do
      :show -> {:noreply, load_one(socket, params["key"])}
      _ -> {:noreply, load_all(socket)}
    end
  end

  defp load_all(socket) do
    groups = BallotMeasures.grouped()

    assign(socket,
      props: Enum.filter(groups, &(&1.kind == "prop")),
      local: Enum.filter(groups, &(&1.kind != "prop")),
      other: BallotMeasures.other(),
      counts: BallotMeasures.counts(),
      measure: nil,
      failed: false
    )
  rescue
    e ->
      require Logger
      Logger.error("ballot measures failed: #{Exception.message(e)}")
      assign(socket, props: [], local: [], other: [], counts: nil, measure: nil, failed: true)
  end

  defp load_one(socket, key) do
    assign(socket,
      measure: BallotMeasures.get(key),
      failed: false,
      props: [],
      local: [],
      other: [],
      counts: nil
    )
  rescue
    e ->
      require Logger
      Logger.error("ballot measure #{inspect(key)} failed: #{Exception.message(e)}")
      assign(socket, measure: nil, failed: true, props: [], local: [], other: [], counts: nil)
  end

  @impl true
  def render(%{live_action: :show} = assigns) do
    ~H"""
    <Layouts.app flash={@flash} nav={:measures} full_width>
      <main style="padding:28px 40px 56px;max-width:980px" id="measure-page">
        <div :if={@failed} class="text-sm" id="measure-error">This page did not load. Try again.</div>
        <div :if={!@failed && is_nil(@measure)} id="measure-not-found">
          <h1 style="font-size:26px;font-weight:800;color:var(--ca-navy)">No measure found</h1>
          <p style="color:var(--ca-muted)">
            <.link navigate={~p"/measures"}>All measures</.link>
          </p>
        </div>

        <%= if @measure do %>
          <div>
            <p class="ca-breadcrumb">
              <.link navigate={~p"/"}>Home</.link> / <.link navigate={~p"/measures"}>Measures</.link>
            </p>
            <h1 style="margin:0;font-size:30px;font-weight:800;color:var(--ca-navy)">
              {@measure.label}<span :if={@measure.kind != "prop"}> · {@measure.place}</span>
            </h1>
            <p :if={@measure.official_title} class="text-lg" id="measure-title">
              {@measure.official_title}
            </p>
            <p class="text-sm opacity-70">
              <span :if={@measure.election}>Election {@measure.election}.</span>
              <a
                :if={@measure.guide_url}
                href={@measure.guide_url}
                target="_blank"
                rel="noopener"
                class="link"
              >
                Official voter guide
              </a>
              <span :if={@measure.kind != "prop"}>Local measure; no official title on file.</span>
            </p>
            <p class="text-sm opacity-70">
              Each committee's number is the itemized gifts we loaded, 2023-2024. Neither side is added up:
              money moves between these committees, so a sum would count it twice. Not yet checked against
              official filings.
            </p>
          </div>

          <div class="grid md:grid-cols-2 gap-6" id="measure-sides">
            <.side title="Support" committees={@measure.sides.support} id="measure-support" />
            <.side title="Oppose" committees={@measure.sides.oppose} id="measure-oppose" />
          </div>
          <div :if={@measure.sides.unstated != []} id="measure-unstated">
            <.side
              title="Stance not stated"
              committees={@measure.sides.unstated}
              id="measure-unstated-list"
            />
          </div>
        <% end %>
      </main>
    </Layouts.app>
    """
  end

  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} nav={:measures} full_width>
      <main style="padding:28px 40px 56px;max-width:980px" id="ballot-measures-page">
        <div>
          <h1 style="margin:0 0 6px;font-size:30px;font-weight:800;color:var(--ca-navy)">
            Ballot measures
          </h1>
          <p style="color:var(--ca-muted)">
            Statewide propositions carry the Secretary of State's official title. Committees are linked from
            their own cover pages, or from their own name when it says which side they are on. No measure or
            side is ever added up. Not yet checked against official filings.
          </p>
        </div>

        <div :if={@failed} class="alert alert-error text-sm" id="ballot-measures-error">
          The measure list did not load. Try again.
        </div>

        <div :if={@counts} class="text-sm opacity-70" id="ballot-measures-counts">
          {plural(@counts.groups, "grouped measure")} · {plural(@counts.other, "link")} listed as written · {plural(
            @counts.hard_to_decide,
            "link"
          )} marked for a human to look at
        </div>

        <section :if={@props != []} class="space-y-3" id="ballot-measures-props">
          <h2 class="text-lg font-semibold">Statewide propositions</h2>
          <ul class="space-y-2">
            <li :for={m <- @props} class="border rounded p-3" id={"measure-" <> key_id(m.key)}>
              <div class="font-medium">
                <.link navigate={~p"/measures/#{m.key}"} class="link">{m.label}</.link>
                <span class="opacity-70 text-sm">· election {m.election}</span>
              </div>
              <div class="text-sm">{m.official_title}</div>
              <div class="text-sm opacity-70">
                {plural(m.support_n, "committee")} in support · {plural(m.oppose_n, "committee")} opposed<span :if={
                  m.unstated_n > 0
                }> · {m.unstated_n} stance not stated</span>
              </div>
            </li>
          </ul>
        </section>

        <section :if={@local != []} class="space-y-3" id="ballot-measures-grouped">
          <h2 class="text-lg font-semibold">Local measures</h2>
          <ul class="space-y-2">
            <li :for={m <- @local} class="border rounded p-3" id={"measure-" <> key_id(m.key)}>
              <div class="font-medium">
                <.link navigate={~p"/measures/#{m.key}"} class="link">{m.label} · {m.place}</.link>
                <span class="opacity-70 text-sm">· election {m.election}</span>
              </div>
              <div class="text-sm opacity-70">
                {plural(m.support_n, "committee")} in support · {plural(m.oppose_n, "committee")} opposed
              </div>
            </li>
          </ul>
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
                <.link navigate={~p"/committees/#{o.filer_id}"} class="link" title={o.name}>{shorten(
                  o.name
                )}</.link>
                — {o.stance}
                <span :if={o.hard_to_decide} class="opacity-70">· {o.hard_to_decide}</span>
              </div>
            </li>
          </ul>
        </section>
      </main>
    </Layouts.app>
    """
  end

  attr :title, :string, required: true
  attr :committees, :list, required: true
  attr :id, :string, required: true

  defp side(assigns) do
    ~H"""
    <section class="space-y-3" id={@id}>
      <h2 class="text-lg font-semibold">
        {@title}
        <span class="text-sm font-normal opacity-70">· {plural(length(@committees), "committee")}</span>
      </h2>
      <div :if={@committees == []} class="text-sm opacity-70">No committee on file.</div>
      <div :for={c <- @committees} class="border rounded p-3 space-y-1 text-sm">
        <div class="font-medium">
          <.link navigate={~p"/committees/#{c.filer_id}"} class="link" title={c.name}>{shorten(c.name)}</.link>
        </div>
        <div>
          Received {money(c.received)}
          <span class="opacity-70">· {plural(c.gifts, "itemized gift")}</span>
        </div>
        <div :if={c.source == "committee name"} class="opacity-70">
          Linked by its own name only; its cover pages name no measure.
        </div>
        <div :if={c.top_donors != []}>
          <div class="opacity-70">Biggest donors</div>
          <ul class="list-disc list-inside">
            <li :for={d <- c.top_donors}>
              <.link navigate={~p"/donors/#{d.group_id}"} class="link">{d.name}</.link>
              <span :if={d.city} class="opacity-70">· {d.city}</span> · {money(d.total)}
            </li>
          </ul>
        </div>
      </div>
    </section>
    """
  end

  defp key_id(key), do: String.replace(key, ~r/[^A-Za-z0-9]/, "-")
end
