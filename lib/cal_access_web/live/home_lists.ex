defmodule CalAccessWeb.HomeLists do
  @moduledoc """
  The browse lists under the home page's search box: biggest donors,
  committees that received the most, biggest single gifts, ballot measures,
  browse-by links and "Surprise me". All from precomputed tables.
  """
  use CalAccessWeb, :html
  import CalAccessWeb.Format, only: [money: 1]

  attr :donors, :list, required: true
  attr :committees, :list, required: true
  attr :gifts, :list, required: true
  attr :measures, :list, required: true

  def home_lists(assigns) do
    ~H"""
    <div class="space-y-8" id="home-lists">
      <p class="text-sm opacity-70">
        Everything below is itemized gifts we loaded, 2023-2024. It is not everything a
        committee raised. Money passed between committees can be counted more than once.
        One donor may appear more than once under different spellings.
      </p>

      <section id="home-top-donors" class="space-y-2">
        <h2 class="text-lg font-semibold">
          Biggest donors
          <.link navigate={~p"/donors"} class="link text-sm font-normal ml-2">see all</.link>
        </h2>
        <ol class="list-decimal list-inside text-sm space-y-1">
          <li :for={d <- @donors}>
            <.link navigate={~p"/donors/#{d.id}"} class="link">{d.name}</.link>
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
            <.link navigate={~p"/committees/#{c.filer_id}"} class="link">{c.name}</.link>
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
              <.link navigate={~p"/donors/#{g.donor_group_id}"} class="link">{g.donor_name}</.link>
            <% else %>
              {g.donor_name}
            <% end %>
            to
            <%= if g.recipient_filer_id do %>
              <.link navigate={~p"/committees/#{g.recipient_filer_id}"} class="link">{g.recipient}</.link>
            <% else %>
              {g.recipient}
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
            <.link navigate={~p"/measures##{m.anchor}"} class="link">{m.label}</.link>
            <span class="opacity-70">· {m.committees} committees</span>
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
end
