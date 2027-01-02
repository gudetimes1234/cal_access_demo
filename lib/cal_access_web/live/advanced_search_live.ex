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
          style="display:grid;grid-template-columns:repeat(auto-fit, minmax(240px, 1fr));gap:16px;margin:20px 0"
        >
          <label class="ca-field"><span>Donor</span>
          <input type="text" name="donor" value={@form["donor"]} class="ca-input" id="as-donor" /></label>
          <label class="ca-field"><span>Employer</span>
          <input
            type="text"
            name="employer"
            value={@form["employer"]}
            class="ca-input"
            id="as-employer"
          /></label>
          <label class="ca-field"><span>City (whole name)</span>
          <input type="text" name="city" value={@form["city"]} class="ca-input" id="as-city" /></label>
          <label class="ca-field"><span>Recipient (committee)</span>
          <input
            type="text"
            name="recipient"
            value={@form["recipient"]}
            class="ca-input"
            id="as-recipient"
          /></label>
          <label class="ca-field"><span>Amount from ($)</span>
          <input
            type="text"
            inputmode="decimal"
            name="amount_min"
            value={@form["amount_min"]}
            class="ca-input"
            id="as-amount-min"
          /></label>
          <label class="ca-field"><span>Amount to ($)</span>
          <input
            type="text"
            inputmode="decimal"
            name="amount_max"
            value={@form["amount_max"]}
            class="ca-input"
            id="as-amount-max"
          /></label>
          <label class="ca-field"><span>Date from</span>
          <input
            type="date"
            name="date_from"
            value={@form["date_from"]}
            class="ca-input"
            id="as-date-from"
          /></label>
          <label class="ca-field"><span>Date to</span>
          <input type="date" name="date_to" value={@form["date_to"]} class="ca-input" id="as-date-to" /></label>
          <div style="grid-column:1 / -1">
            <button type="submit" class="ca-button" id="as-submit">Search</button>
          </div>
        </form>

        <div :if={@searching} style="color:var(--ca-muted)" id="as-searching">Searching…</div>
        <div :if={@error} class="ca-notice" id="as-error">{@error}</div>

        <div :if={@result} id="as-results" style="margin-top:16px">
          <div style="color:var(--ca-muted);margin-bottom:12px">
            <span :if={@result.rows == []}>No gifts match.</span>
            <span :if={@result.rows != []}>
              {length(@result.rows)} largest matches<span :if={@result.more?}>; there are more than 50</span>
              · {@result.ms} ms
            </span>
          </div>

          <div :if={@result.rows != []} class="ca-table-wrap">
            <table class="ca-data-table">
              <thead>
                <tr>
                  <th>Donor</th>
                  <th>Employer</th>
                  <th>City</th>
                  <th>Recipient</th>
                  <th class="ca-amount">Amount</th>
                  <th>Date</th>
                  <th>PDF</th>
                </tr>
              </thead>
              <tbody>
                <tr :for={g <- @result.rows}>
                  <td>
                    <%= if g.donor_group_id do %>
                      <.link navigate={~p"/donors/#{g.donor_group_id}"}>{g.donor}</.link>
                    <% else %>
                      {g.donor}
                    <% end %>
                  </td>
                  <td>
                    <.link :if={g.employer} navigate={~p"/donors?employer=#{g.employer}"}>{g.employer}</.link>
                  </td>
                  <td>
                    <.link :if={g.city} navigate={~p"/donors?city=#{g.city}"}>{g.city}</.link><span :if={
                      g.city && g.state
                    }>, {g.state}</span>
                  </td>
                  <td>
                    <.link
                      :if={g.recipient_filer_id}
                      navigate={~p"/committees/#{g.recipient_filer_id}"}
                    >{g.recipient}</.link>
                    <span :if={!g.recipient_filer_id}>{g.recipient}</span>
                  </td>
                  <td class="ca-amount">{money(g.amount)}</td>
                  <td style="white-space:nowrap">
                    {g.rcpt_date}<span
                      :if={g.date_may_be_typo}
                      style="color:var(--ca-muted)"
                    > (may be a typo)</span>
                    <span :if={g.flag_label} style="color:var(--ca-muted)"><br />{g.flag_label}, not counted in any subtotal</span>
                  </td>
                  <td><.link href={g.pdf_url} target="_blank">PDF</.link></td>
                </tr>
              </tbody>
            </table>
          </div>
        </div>
      </main>
    </Layouts.app>
    """
  end
end
