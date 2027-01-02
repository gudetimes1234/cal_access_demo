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
      <main style="padding:28px 40px 56px;max-width:1180px" id="measure-page">
        <div :if={@failed} class="ca-notice" id="measure-error">
          This page did not load. Try again.
        </div>
        <div :if={!@failed && is_nil(@measure)} id="measure-not-found">
          <h1 style="font-size:26px;font-weight:800;color:var(--ca-navy)">No measure found</h1>
          <p style="color:var(--ca-muted)">
            <.link navigate={~p"/measures"}>All measures</.link>
          </p>
        </div>

        <%= if @measure do %>
          <p class="ca-breadcrumb">
            <.link navigate={~p"/"}>Home</.link>
            / <.link navigate={~p"/measures"}>Ballot measures</.link>
            / {@measure.label}<span :if={@measure.kind != "prop"}> · {@measure.place}</span>
          </p>

          <div class="ca-page-head">
            <div style="flex:1 1 440px">
              <h1 id="measure-name">
                {@measure.label}<span :if={@measure.kind != "prop"}> · {@measure.place}</span>
              </h1>
              <p :if={@measure.official_title} class="ca-page-subtitle" id="measure-title">
                {@measure.official_title}
              </p>
              <p :if={!@measure.official_title && @measure.kind != "prop"} class="ca-page-subtitle">
                Local measure; no official title on file.
              </p>
              <p style="margin:8px 0 0;color:var(--ca-muted)">
                <span :if={@measure.election}>Election {@measure.election}.</span>
                <a :if={@measure.guide_url} href={@measure.guide_url} target="_blank" rel="noopener">
                  Official voter guide
                </a>
              </p>
            </div>
            <div style="flex:0 0 auto">
              <p style="margin:0 0 8px;font-weight:700">Election cycle</p>
              <div class="ca-pills">
                <button type="button" aria-pressed="true">2023 to 2024</button>
              </div>
            </div>
          </div>

          <dl class="ca-page-stats">
            <div>
              <dt>Committees in support</dt><dd>{length(@measure.sides.support)}</dd>
            </div>
            <div>
              <dt>Committees opposed</dt><dd>{length(@measure.sides.oppose)}</dd>
            </div>
            <div :if={@measure.sides.unstated != []}>
              <dt>Stance not stated</dt><dd>{length(@measure.sides.unstated)}</dd>
            </div>
          </dl>

          <p class="ca-notice" style="margin:0 0 24px">
            Each committee's number is the itemized gifts we loaded, 2023-2024. Neither side is added up:
            money moves between these committees, so a sum would count it twice. Not yet checked against
            official filings.
          </p>

          <.side title="Support" committees={@measure.sides.support} id="measure-support" />
          <.side title="Oppose" committees={@measure.sides.oppose} id="measure-oppose" />
          <.side
            :if={@measure.sides.unstated != []}
            title="Stance not stated"
            committees={@measure.sides.unstated}
            id="measure-unstated"
          />
        <% end %>
      </main>
    </Layouts.app>
    """
  end

  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} nav={:measures} full_width>
      <main style="padding:28px 40px 56px;max-width:1180px" id="ballot-measures-page">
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

        <div :if={@failed} class="ca-notice" id="ballot-measures-error">
          The measure list did not load. Try again.
        </div>

        <div :if={@counts} style="color:var(--ca-muted);margin:0 0 24px" id="ballot-measures-counts">
          {plural(@counts.groups, "grouped measure")} · {plural(@counts.other, "link")} listed as written · {plural(
            @counts.hard_to_decide,
            "link"
          )} marked for a human to look at
        </div>

        <section :if={@props != []} style="margin:0 0 32px" id="ballot-measures-props">
          <h2 style="margin:0 0 12px;font-size:22px;font-weight:800;color:var(--ca-navy)">
            Statewide propositions
          </h2>
          <ul class="ca-card-list">
            <li :for={m <- @props} id={"measure-" <> key_id(m.key)}>
              <div style="font-weight:700">
                <.link navigate={~p"/measures/#{m.key}"}>{m.label}</.link>
                <span style="color:var(--ca-muted);font-weight:400">· election {m.election}</span>
              </div>
              <div>{m.official_title}</div>
              <div style="color:var(--ca-muted)">
                {plural(m.support_n, "committee")} in support · {plural(m.oppose_n, "committee")} opposed<span :if={
                  m.unstated_n > 0
                }> · {m.unstated_n} stance not stated</span>
              </div>
            </li>
          </ul>
        </section>

        <section :if={@local != []} style="margin:0 0 32px" id="ballot-measures-grouped">
          <h2 style="margin:0 0 12px;font-size:22px;font-weight:800;color:var(--ca-navy)">
            Local measures
          </h2>
          <ul class="ca-card-list">
            <li :for={m <- @local} id={"measure-" <> key_id(m.key)}>
              <div style="font-weight:700">
                <.link navigate={~p"/measures/#{m.key}"}>{m.label} · {m.place}</.link>
                <span style="color:var(--ca-muted);font-weight:400">· election {m.election}</span>
              </div>
              <div style="color:var(--ca-muted)">
                {plural(m.support_n, "committee")} in support · {plural(m.oppose_n, "committee")} opposed
              </div>
            </li>
          </ul>
        </section>

        <section style="margin:0 0 32px" id="ballot-measures-other">
          <h2 style="margin:0 0 12px;font-size:22px;font-weight:800;color:var(--ca-navy)">
            Other measures, as written
          </h2>
          <div :if={@other == [] && !@failed} style="color:var(--ca-muted)">None.</div>
          <ul class="ca-card-list">
            <li :for={o <- @other}>
              <div>
                <span :if={o.number}>No. {o.number} · </span>
                <span :if={o.name_as_written}>“{o.name_as_written}”</span>
                <span :if={!o.name_as_written} style="color:var(--ca-muted)">(no name given)</span>
                <span :if={o.place}> · {o.place}</span>
                <span :if={o.election}> · election {o.election}</span>
                <span :if={!o.election} style="color:var(--ca-muted)"> · election not given</span>
              </div>
              <div>
                <.link navigate={~p"/committees/#{o.filer_id}"} title={o.name}>{shorten(o.name)}</.link>
                — {o.stance}
                <span :if={o.hard_to_decide} style="color:var(--ca-muted)">· {o.hard_to_decide}</span>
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
    <section id={@id} style="margin:0 0 32px">
      <h2 style="margin:0 0 4px;font-size:22px;font-weight:800;color:var(--ca-navy)">
        {@title}
        <span style="font-size:16px;font-weight:400;color:var(--ca-muted)">
          · {plural(length(@committees), "committee")}
        </span>
      </h2>
      <p :if={@committees == []} style="color:var(--ca-muted)">No committee on file.</p>
      <div :if={@committees != []} class="ca-table-wrap" style="margin-top:12px">
        <table class="ca-data-table">
          <thead>
            <tr>
              <th>Committee</th>
              <th class="ca-extra-cols">Biggest donors</th>
              <th class="ca-amount">Itemized gifts received</th>
              <th class="ca-amount">Gifts</th>
            </tr>
          </thead>
          <tbody>
            <tr :for={c <- @committees}>
              <td>
                <.link navigate={~p"/committees/#{c.filer_id}"} title={c.name}>{shorten(c.name)}</.link>
                <div :if={c.source == "committee name"} style="color:var(--ca-muted);font-size:14px">
                  Linked by its own name only; its cover pages name no measure.
                </div>
              </td>
              <td class="ca-extra-cols">
                <span :if={c.top_donors == []} style="color:var(--ca-muted)">—</span>
                <ul :if={c.top_donors != []} style="margin:0;padding-left:18px">
                  <li :for={d <- c.top_donors}>
                    <.link navigate={~p"/donors/#{d.group_id}"}>{d.name}</.link>
                    <span :if={d.city} style="color:var(--ca-muted)">· {d.city}</span>
                    · {money(d.total)}
                  </li>
                </ul>
              </td>
              <td class="ca-amount">{money(c.received)}</td>
              <td class="ca-amount">{c.gifts}</td>
            </tr>
          </tbody>
        </table>
      </div>
    </section>
    """
  end

  defp key_id(key), do: String.replace(key, ~r/[^A-Za-z0-9]/, "-")
end
