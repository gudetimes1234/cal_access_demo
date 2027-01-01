defmodule CalAccessWeb.HomeLists do
  @moduledoc """
  The browse lists under the home page's search box: biggest donors,
  committees that received the most, biggest single gifts, ballot measures,
  browse-by links and "Surprise me". All from precomputed tables.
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
    <div class="space-y-8" id="home-lists">
      <p class="text-sm opacity-70">
        Everything below is itemized gifts we loaded, 2023-2024. It is not everything a
        committee raised. Money passed between committees can be counted more than once.
        Donors are grouped by name, city and employer, compared without regard to capitals or
        spacing; other spellings stay separate.
      </p>

      <section id="home-fights" class="space-y-3">
        <h2 class="text-lg font-semibold">
          Biggest ballot measure fights
          <.link navigate={~p"/measures"} class="link text-sm font-normal ml-2">all measures</.link>
        </h2>
        <p class="text-sm opacity-70">
          Ranked by the largest single committee on either side. Sides are never added up.
        </p>
        <div
          :for={m <- @fights}
          class="border rounded p-3 space-y-2"
          id={"fight-" <> String.replace(m.key, ~r/[^A-Za-z0-9]/, "-")}
        >
          <div>
            <.link navigate={~p"/measures/#{m.key}"} class="link font-medium">{m.label}</.link>
            <span :if={m.kind != "prop"}> · {m.place}</span>
            <span :if={m.official_title} class="text-sm">{m.official_title}</span>
          </div>
          <div class="grid sm:grid-cols-2 gap-3 text-sm">
            <.fight_side title="Support" committees={m.sides.support} n={m.support_n} />
            <.fight_side title="Oppose" committees={m.sides.oppose} n={m.oppose_n} />
          </div>
        </div>
      </section>

      <section id="home-top-donors" class="space-y-2">
        <h2 class="text-lg font-semibold">
          Biggest donors
          <.link navigate={~p"/donors"} class="link text-sm font-normal ml-2">see all</.link>
        </h2>
        <ol class="list-decimal list-inside text-sm space-y-1">
          <li :for={d <- @donors}>
            <.link navigate={~p"/donors/#{d.id}"} class="link" title={d.name}>{shorten(d.name)}</.link>
            <span class="opacity-70">· {d.city}</span> · {money(d.total)}
          </li>
        </ol>
      </section>

      <section id="home-top-committees" class="space-y-2">
        <h2 class="text-lg font-semibold">
          Committees that received the most
          <.link navigate={~p"/committees"} class="link text-sm font-normal ml-2">see all</.link>
        </h2>
        <ol class="list-decimal list-inside text-sm space-y-1">
          <li :for={c <- @committees}>
            <.link navigate={~p"/committees/#{c.filer_id}"} class="link" title={c.name}>{shorten(
              c.name
            )}</.link>
            · {money(c.total)}
          </li>
        </ol>
      </section>

      <section id="home-biggest-gifts" class="space-y-2">
        <h2 class="text-lg font-semibold">Biggest single gifts</h2>
        <ol class="list-decimal list-inside text-sm space-y-1">
          <li :for={g <- @gifts}>
            {money(g.amount)} on {g.rcpt_date} from
            <%= if g.donor_group_id do %>
              <.link navigate={~p"/donors/#{g.donor_group_id}"} class="link" title={g.donor_name}>{shorten(
                g.donor_name
              )}</.link>
            <% else %>
              {shorten(g.donor_name)}
            <% end %>
            to
            <%= if g.recipient_filer_id do %>
              <.link
                navigate={~p"/committees/#{g.recipient_filer_id}"}
                class="link"
                title={g.recipient}
              >{shorten(g.recipient)}</.link>
            <% else %>
              {shorten(g.recipient)}
            <% end %>
            — <.link href={g.pdf_url} target="_blank" class="link">PDF</.link>
          </li>
        </ol>
      </section>

      <section id="home-measures" class="space-y-2">
        <h2 class="text-lg font-semibold">
          Ballot measures
          <.link navigate={~p"/measures"} class="link text-sm font-normal ml-2">see all</.link>
        </h2>
        <ul class="text-sm space-y-1">
          <li :for={m <- @measures}>
            <.link navigate={~p"/measures/#{m.key}"} class="link">{m.label}</.link>
            <span :if={m.official_title} class="text-sm">{m.official_title}</span>
            <span class="opacity-70">· {plural(m.committees, "committee")}</span>
          </li>
        </ul>
      </section>

      <section id="home-browse" class="space-y-2">
        <h2 class="text-lg font-semibold">Browse by</h2>
        <ul class="flex flex-wrap gap-3 text-sm">
          <li><.link navigate={~p"/candidates"} class="link">Office</.link></li>
          <li><.link navigate={~p"/parties"} class="link">Party</.link></li>
          <li><.link navigate={~p"/cities"} class="link">City</.link></li>
          <li><.link navigate={~p"/employers"} class="link">Employer</.link></li>
        </ul>
      </section>

      <section id="home-surprise">
        <.link href={~p"/surprise"} class="btn btn-primary btn-sm">Surprise me</.link>
        <span class="text-sm opacity-70 ml-2">opens a random committee that has gifts</span>
      </section>
    </div>
    """
  end

  attr :title, :string, required: true
  attr :committees, :list, required: true
  attr :n, :integer, required: true

  defp fight_side(assigns) do
    ~H"""
    <div>
      <div class="font-medium">
        {@title} <span class="opacity-70 font-normal">· {plural(@n, "committee")}</span>
      </div>
      <ul :if={@committees != []} class="list-disc list-inside">
        <li :for={c <- @committees}>
          <.link navigate={~p"/committees/#{c.filer_id}"} class="link" title={c.name}>{shorten(c.name)}</.link>
          · {money(c.received)}
        </li>
      </ul>
      <div :if={@committees == []} class="opacity-70">No committee on file.</div>
    </div>
    """
  end
end
