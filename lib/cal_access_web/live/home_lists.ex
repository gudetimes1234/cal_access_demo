defmodule CalAccessWeb.HomeLists do
  @moduledoc """
  The browse lists under the home page's search box: biggest ballot
  measure fights, biggest donors, committees that received the most,
  biggest single gifts, ballot measures, browse-by links and "Surprise
  me". All from precomputed tables. Styled per the prompt 24 mockup
  (design/home.html) -- shared `.ca-*` classes from app.css.
  """
  use CalAccessWeb, :html
  import CalAccessWeb.Format, only: [money: 1, plural: 2, shorten: 1]

  attr :donors, :list, required: true
  attr :committees, :list, required: true
  attr :gifts, :list, required: true
  attr :measures, :list, required: true
  attr :fights, :list, required: true

  def home_lists(assigns) do
    ~H"""
    <div id="home-lists">
      <section style="padding:40px" id="home-fights">
        <div style="display:flex;flex-wrap:wrap;align-items:baseline;justify-content:space-between;gap:4px 24px">
          <h2 style="margin:0;font-size:30px;line-height:1.2;font-weight:800;color:var(--ca-navy)">
            Biggest ballot measure fights
          </h2>
          <.link navigate={~p"/measures"} style="font-weight:600">See all measures</.link>
        </div>
        <p style="margin:8px 0 24px;max-width:680px;color:var(--ca-muted)">
          Everything below is itemized gifts we loaded, 2023-2024. It is not everything a
          committee raised. Money passed between committees can be counted more than once.
          Donors are grouped by name, city and employer, compared without regard to capitals or
          spacing; other spellings stay separate. We don't add up a side here, because
          committees pass money to each other.
        </p>
        <div
          :for={m <- @fights}
          class="ca-fight-card"
          id={"fight-" <> String.replace(m.key, ~r/[^A-Za-z0-9]/, "-")}
        >
          <h3>
            <.link navigate={~p"/measures/#{m.key}"}>{m.label}</.link>
            <span :if={m.kind != "prop"} style="font-weight:400"> · {m.place}</span>
            <span :if={m.official_title} style="font-weight:400">{m.official_title}</span>
          </h3>
          <div class="ca-fight-card-body">
            <.fight_side
              title="Support"
              committees={m.sides.support}
              n={m.support_n}
              max={fight_max(m)}
              class="ca-support"
            />
            <.fight_side
              title="Oppose"
              committees={m.sides.oppose}
              n={m.oppose_n}
              max={fight_max(m)}
              class="ca-oppose"
            />
          </div>
        </div>
      </section>

      <section style="display:grid;grid-template-columns:repeat(auto-fit,minmax(340px,1fr));gap:40px 56px;padding:8px 40px 40px">
        <div id="home-top-donors">
          <div style="display:flex;align-items:baseline;justify-content:space-between;gap:16px;padding-bottom:10px;border-bottom:3px solid var(--ca-navy)">
            <h2 style="margin:0;font-size:24px;font-weight:800;color:var(--ca-navy)">
              Biggest donors
            </h2>
            <.link navigate={~p"/donors"} style="font-weight:600">See all</.link>
          </div>
          <table class="ca-list-table">
            <tbody>
              <tr :for={d <- @donors}>
                <th scope="row" style="width:68%;text-align:left;font-weight:400">
                  <.link navigate={~p"/donors/#{d.id}"} title={d.name}>{shorten(d.name)}</.link>
                </th>
                <td style="width:32%;text-align:right;font-weight:700">{money(d.total)}</td>
              </tr>
            </tbody>
          </table>
        </div>
        <div id="home-top-committees">
          <div style="display:flex;align-items:baseline;justify-content:space-between;gap:16px;padding-bottom:10px;border-bottom:3px solid var(--ca-navy)">
            <h2 style="margin:0;font-size:24px;font-weight:800;color:var(--ca-navy)">
              Committees that received the most
            </h2>
            <.link navigate={~p"/committees"} style="font-weight:600;white-space:nowrap">See all</.link>
          </div>
          <table class="ca-list-table">
            <tbody>
              <tr :for={c <- @committees}>
                <th scope="row" style="width:68%;text-align:left;font-weight:400">
                  <.link navigate={~p"/committees/#{c.filer_id}"} title={c.name}>{shorten(c.name)}</.link>
                </th>
                <td style="width:32%;text-align:right;font-weight:700">{money(c.total)}</td>
              </tr>
            </tbody>
          </table>
        </div>
      </section>

      <section style="padding:0 40px 40px" id="home-biggest-gifts">
        <h2 style="margin:0 0 16px;font-size:24px;font-weight:800;color:var(--ca-navy)">
          Biggest single gifts
        </h2>
        <table class="ca-list-table">
          <tbody>
            <tr :for={g <- @gifts}>
              <td style="width:72%">
                {money(g.amount)} on {g.rcpt_date} from
                <%= if g.donor_group_id do %>
                  <.link navigate={~p"/donors/#{g.donor_group_id}"} title={g.donor_name}>{shorten(
                    g.donor_name
                  )}</.link>
                <% else %>
                  {shorten(g.donor_name)}
                <% end %>
                to
                <%= if g.recipient_filer_id do %>
                  <.link navigate={~p"/committees/#{g.recipient_filer_id}"} title={g.recipient}>{shorten(
                    g.recipient
                  )}</.link>
                <% else %>
                  {shorten(g.recipient)}
                <% end %>
              </td>
              <td style="width:28%;text-align:right">
                <.link href={g.pdf_url} target="_blank">See PDF</.link>
              </td>
            </tr>
          </tbody>
        </table>
      </section>

      <section style="padding:0 40px 40px" id="home-measures">
        <div style="display:flex;align-items:baseline;justify-content:space-between;gap:16px">
          <h2 style="margin:0;font-size:24px;font-weight:800;color:var(--ca-navy)">
            Ballot measures
          </h2>
          <.link navigate={~p"/measures"} style="font-weight:600">See all</.link>
        </div>
        <table class="ca-list-table">
          <tbody>
            <tr :for={m <- @measures}>
              <th scope="row" style="text-align:left;font-weight:400">
                <.link navigate={~p"/measures/#{m.key}"}>{m.label}</.link>
                <span :if={m.official_title} style="font-weight:400">{m.official_title}</span>
              </th>
              <td style="text-align:right;color:var(--ca-muted)">
                {plural(m.committees, "committee")}
              </td>
            </tr>
          </tbody>
        </table>
      </section>

      <section style="padding:0 40px 48px" id="home-browse">
        <h2 style="margin:0 0 16px;font-size:24px;font-weight:800;color:var(--ca-navy)">Browse by</h2>
        <div class="ca-browse-grid">
          <.link navigate={~p"/candidates"}>Office</.link>
          <.link navigate={~p"/parties"}>Party</.link>
          <.link navigate={~p"/cities"}>City</.link>
          <.link navigate={~p"/employers"}>Employer</.link>
        </div>
      </section>

      <section style="padding:0 40px 48px" id="home-surprise">
        <.link href={~p"/surprise"} class="ca-hero-actions" style="display:inline-flex">
          <span style="background:var(--ca-navy);color:#fff;padding:0 16px;min-height:44px;display:flex;align-items:center;border:1px solid var(--ca-navy);border-radius:4px;font-weight:600">
            Surprise me
          </span>
        </.link>
        <span style="color:var(--ca-muted);margin-left:8px">opens a random committee that has gifts</span>
      </section>
    </div>
    """
  end

  # Meter widths (prompt 24 mockup): each committee's bar is scaled against
  # the largest single committee in *this* fight, on either side -- the
  # same 100%-is-the-biggest-row scale the mockup uses (checked by hand
  # against Prop 33's own numbers).
  defp fight_max(m) do
    (m.sides.support ++ m.sides.oppose)
    |> Enum.map(&Decimal.to_float(&1.received))
    |> case do
      [] -> 1.0
      list -> Enum.max(list)
    end
  end

  attr :title, :string, required: true
  attr :committees, :list, required: true
  attr :n, :integer, required: true
  attr :max, :float, required: true
  attr :class, :string, required: true

  defp fight_side(assigns) do
    ~H"""
    <div class="ca-fight-side">
      <h4 style="margin:0;font-size:16px">
        {@title}
        <span style="font-weight:400;color:var(--ca-muted)">· {plural(@n, "committee")}</span>
      </h4>
      <div :if={@committees == []} style="color:var(--ca-muted)">No committee on file.</div>
      <div :for={c <- @committees}>
        <div class="ca-fight-row-head">
          <.link navigate={~p"/committees/#{c.filer_id}"} title={c.name}>{shorten(c.name)}</.link>
          <strong>{money(c.received)}</strong>
        </div>
        <div class={["ca-fight-meter", @class]} style={"width:#{meter_pct(c.received, @max)}%"}></div>
      </div>
    </div>
    """
  end

  defp meter_pct(received, max) when max > 0 do
    received |> Decimal.to_float() |> Kernel./(max) |> Kernel.*(100) |> Float.round(1)
  end

  defp meter_pct(_received, _max), do: 0
end
