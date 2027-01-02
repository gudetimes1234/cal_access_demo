defmodule CalAccessWeb.AdvancedSearchLive do
  use CalAccessWeb, :live_view

  alias CalAccess.AdvancedSearch

  @fields ~w(donor employer city recipient amount_min amount_max date_from date_to)

  @impl true
  def mount(_params, _session, socket) do
    {:ok,
     socket
     |> assign(:noindex, true)
     |> assign(:form, Map.new(@fields, &{&1, ""}))
     |> assign(:result, nil)
     |> assign(:error, nil)
     |> assign(:searching, false)}
  end

  @impl true
  def handle_event("search", params, socket) do
    form = Map.new(@fields, &{&1, Map.get(params, &1, "")})
    send(self(), {:run, form})
    {:noreply, socket |> assign(:form, form) |> assign(:searching, true) |> assign(:error, nil)}
  end

  @impl true
  def handle_info({:run, form}, socket) do
    socket =
      case AdvancedSearch.search(form) do
        {:ok, result} ->
          assign(socket, result: result, error: nil)

        {:error, :empty} ->
          assign(socket, result: nil, error: "Fill in at least one field.")

        {:error, {:too_short, f}} ->
          assign(socket, result: nil, error: "#{f} needs at least 3 characters.")
      end

    {:noreply, assign(socket, :searching, false)}
  rescue
    e ->
      require Logger
      Logger.error("advanced search failed: #{Exception.message(e)}")

      {:noreply,
       assign(socket,
         result: nil,
         searching: false,
         error: "The search did not finish. Try again."
       )}
  end

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} nav={:search} full_width>
      <main style="padding:28px 40px 56px;max-width:860px" id="advanced-search-page">
        <div>
          <h1 style="margin:0 0 6px;font-size:30px;font-weight:800;color:var(--ca-navy)">
            Advanced search
          </h1>
          <div style="color:var(--ca-muted)">
            Itemized gifts, 2023-2024 cycle, same rows and rules as donor search. Shows the 50 largest
            matches. Donor, employer and recipient match part of a name (3 characters or more);
            city is the whole city name. Not yet checked against official filings.
          </div>
        </div>

        <form
          phx-submit="search"
          id="advanced-search-form"
          class="grid grid-cols-1 sm:grid-cols-2 gap-3 text-sm"
        >
          <label class="space-y-1"><span>Donor</span>
          <input
            type="text"
            name="donor"
            value={@form["donor"]}
            class="input input-bordered w-full"
            id="as-donor"
          /></label>
          <label class="space-y-1"><span>Employer</span>
          <input
            type="text"
            name="employer"
            value={@form["employer"]}
            class="input input-bordered w-full"
            id="as-employer"
          /></label>
          <label class="space-y-1"><span>City (whole name)</span>
          <input
            type="text"
            name="city"
            value={@form["city"]}
            class="input input-bordered w-full"
            id="as-city"
          /></label>
          <label class="space-y-1"><span>Recipient (committee)</span>
          <input
            type="text"
            name="recipient"
            value={@form["recipient"]}
            class="input input-bordered w-full"
            id="as-recipient"
          /></label>
          <label class="space-y-1"><span>Amount from ($)</span>
          <input
            type="text"
            inputmode="decimal"
            name="amount_min"
            value={@form["amount_min"]}
            class="input input-bordered w-full"
            id="as-amount-min"
          /></label>
          <label class="space-y-1"><span>Amount to ($)</span>
          <input
            type="text"
            inputmode="decimal"
            name="amount_max"
            value={@form["amount_max"]}
            class="input input-bordered w-full"
            id="as-amount-max"
          /></label>
          <label class="space-y-1"><span>Date from</span>
          <input
            type="date"
            name="date_from"
            value={@form["date_from"]}
            class="input input-bordered w-full"
            id="as-date-from"
          /></label>
          <label class="space-y-1"><span>Date to</span>
          <input
            type="date"
            name="date_to"
            value={@form["date_to"]}
            class="input input-bordered w-full"
            id="as-date-to"
          /></label>
          <div class="sm:col-span-2">
            <button type="submit" class="btn btn-primary" id="as-submit">Search</button>
          </div>
        </form>

        <div :if={@searching} class="text-sm opacity-70" id="as-searching">Searching…</div>
        <div :if={@error} class="text-sm" id="as-error">{@error}</div>

        <div :if={@result} id="as-results" class="space-y-2">
          <div class="text-sm opacity-70">
            <span :if={@result.rows == []}>No gifts match.</span>
            <span :if={@result.rows != []}>
              {length(@result.rows)} largest matches<span :if={@result.more?}>; there are more than 50</span>
              · {@result.ms} ms
            </span>
          </div>
          <ul class="text-sm space-y-2">
            <li :for={g <- @result.rows} class="border-b pb-2">
              <div>
                <span class="font-medium">{money(g.amount)}</span>
                on {g.rcpt_date}<span
                  :if={g.date_may_be_typo}
                  class="opacity-70"
                > (may be a typo)</span>
                <span :if={g.flag_label} class="opacity-70">· {g.flag_label}, not counted in any subtotal</span>
              </div>
              <div>
                <%= if g.donor_group_id do %>
                  <.link navigate={~p"/donors/#{g.donor_group_id}"} class="link">{g.donor}</.link>
                <% else %>
                  {g.donor}
                <% end %>
                <span :if={g.employer}>
                  ·
                  <.link navigate={~p"/donors?employer=#{g.employer}"} class="link">{g.employer}</.link>
                </span>
                <span :if={g.city}>
                  ·
                  <.link navigate={~p"/donors?city=#{g.city}"} class="link">{g.city}</.link><span :if={
                    g.state
                  }>, {g.state}</span>
                </span>
              </div>
              <div>
                to
                <.link
                  :if={g.recipient_filer_id}
                  navigate={~p"/committees/#{g.recipient_filer_id}"}
                  class="link"
                >{g.recipient}</.link>
                <span :if={!g.recipient_filer_id}>{g.recipient}</span>
                — <.link href={g.pdf_url} target="_blank" class="link">PDF</.link>
              </div>
            </li>
          </ul>
        </div>
      </main>
    </Layouts.app>
    """
  end
end
