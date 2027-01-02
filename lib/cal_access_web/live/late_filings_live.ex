defmodule CalAccessWeb.LateFilingsLive do
  use CalAccessWeb, :live_view

  alias CalAccess.LateFilings

  @tabs ~w(contributions independent_expenditures slate_mailer)

  @impl true
  def mount(_params, _session, socket) do
    {:ok,
     socket
     |> assign(:noindex, true)
     |> assign(:tab, "contributions")
     |> load(1)}
  end

  @impl true
  def handle_event("tab", %{"tab" => tab}, socket) when tab in @tabs do
    {:noreply, socket |> assign(:tab, tab) |> load(1)}
  end

  def handle_event("page", %{"page" => page}, socket) do
    {:noreply, load(socket, String.to_integer(page))}
  end

  defp load(socket, page) do
    result =
      case socket.assigns.tab do
        "contributions" -> LateFilings.recent_contributions(page)
        "independent_expenditures" -> LateFilings.recent_independent_expenditures(page)
        "slate_mailer" -> LateFilings.recent_slate_mailer_payments(page)
      end

    assign(socket, result: result, failed: false)
  rescue
    e ->
      require Logger
      Logger.error("late filings failed: #{Exception.message(e)}")
      assign(socket, result: nil, failed: true)
  end

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} nav={:late} full_width>
      <main style="padding:28px 40px 56px;max-width:980px" id="late-filings-page">
        <div>
          <h1 style="margin:0 0 6px;font-size:30px;font-weight:800;color:var(--ca-navy)">
            Late filings
          </h1>
          <div style="color:var(--ca-muted)">
            24-hour / late reports, 2023-2024 cycle, newest first. Not yet checked against
            official filings. These overlap by design with the committee's regular gift totals
            (a late contribution is typically disclosed again on the regular Form 460 once it
            arrives) -- never added to any gift total.
          </div>
        </div>

        <div class="ca-tabs" id="late-filings-tabs">
          <button
            type="button"
            phx-click="tab"
            phx-value-tab="contributions"
            aria-pressed={@tab == "contributions"}
          >
            Late contributions (497)
          </button>
          <button
            type="button"
            phx-click="tab"
            phx-value-tab="independent_expenditures"
            aria-pressed={@tab == "independent_expenditures"}
          >
            Late independent expenditures (496)
          </button>
          <button
            type="button"
            phx-click="tab"
            phx-value-tab="slate_mailer"
            aria-pressed={@tab == "slate_mailer"}
          >
            Slate mailer late payments (498)
          </button>
        </div>

        <div :if={@failed} class="ca-notice" id="late-filings-error">
          This page did not load. Reload to try again.
        </div>
        <%= if !@failed do %>
          {render_tab(assigns)}
        <% end %>
      </main>
    </Layouts.app>
    """
  end

  defp render_tab(%{tab: "contributions"} = assigns) do
    ~H"""
    <div class="ca-table-wrap">
      <table class="ca-data-table" id="late-contributions-list">
        <thead>
          <tr>
            <th>Date</th>
            <th class="ca-amount">Amount</th>
            <th>From</th>
            <th>To</th>
            <th>PDF</th>
          </tr>
        </thead>
        <tbody>
          <tr :for={c <- @result.rows}>
            <td>{short_date(c.rpt_date)}</td>
            <td class="ca-amount">{money(c.amount)}</td>
            <td :if={c.direction == :received}>{c.other_naml}</td>
            <td :if={c.direction == :made}>
              <.committee_link filer_id={c.filer_id} name={c.filer_naml} />
            </td>
            <td :if={c.direction == :received}>
              <.committee_link filer_id={c.filer_id} name={c.filer_naml} />
            </td>
            <td :if={c.direction == :made}>{c.other_naml}</td>
            <td><.link href={c.pdf_url} target="_blank">See PDF</.link></td>
          </tr>
        </tbody>
      </table>
    </div>
    <.pager
      page={@result.page}
      total_pages={@result.total_pages}
      event="page"
      id="late-filings-pager"
    />
    """
  end

  defp render_tab(%{tab: "independent_expenditures"} = assigns) do
    ~H"""
    <div class="ca-table-wrap">
      <table class="ca-data-table" id="late-ies-list">
        <thead>
          <tr>
            <th>Date</th>
            <th class="ca-amount">Amount</th>
            <th>From</th>
            <th>To</th>
            <th>PDF</th>
          </tr>
        </thead>
        <tbody>
          <tr :for={e <- @result.rows}>
            <td>{short_date(e.rpt_date)}</td>
            <td class="ca-amount">{money(e.amount)}</td>
            <td><.committee_link filer_id={e.filer_id} name={e.filer_naml} /></td>
            <td>
              <span :if={e.sup_opp_cd == "S"}>supporting</span>
              <span :if={e.sup_opp_cd == "O"}>opposing</span>
              {e.cand_naml || e.bal_name}
            </td>
            <td><.link href={e.pdf_url} target="_blank">See PDF</.link></td>
          </tr>
        </tbody>
      </table>
    </div>
    <.pager
      page={@result.page}
      total_pages={@result.total_pages}
      event="page"
      id="late-filings-pager"
    />
    """
  end

  defp render_tab(%{tab: "slate_mailer"} = assigns) do
    ~H"""
    <div class="ca-table-wrap">
      <table class="ca-data-table" id="late-slate-list">
        <thead>
          <tr>
            <th>Date</th>
            <th class="ca-amount">Amount</th>
            <th>From</th>
            <th>To</th>
            <th>PDF</th>
          </tr>
        </thead>
        <tbody>
          <tr :for={s <- @result.rows}>
            <td>{short_date(s.rpt_date)}</td>
            <td class="ca-amount">{money(s.amount)}</td>
            <td :if={s.kind == "payment"}>{s.payor_naml}</td>
            <td :if={s.kind != "payment"}>
              <.committee_link filer_id={s.filer_id} name={s.filer_naml} />
            </td>
            <td :if={s.kind == "payment"}>
              <.committee_link filer_id={s.filer_id} name={s.filer_naml} />
            </td>
            <td :if={s.kind != "payment"}>
              <span :if={s.sup_opp_cd == "S"}>supporting</span>
              <span :if={s.sup_opp_cd == "O"}>opposing</span>
              {s.cand_naml || s.bal_name}
            </td>
            <td><.link href={s.pdf_url} target="_blank">See PDF</.link></td>
          </tr>
        </tbody>
      </table>
    </div>
    <.pager
      page={@result.page}
      total_pages={@result.total_pages}
      event="page"
      id="late-filings-pager"
    />
    """
  end

  attr :filer_id, :string, default: nil
  attr :name, :string, default: nil

  defp committee_link(assigns) do
    ~H"""
    <%= if @filer_id do %>
      <.link navigate={~p"/committees/#{@filer_id}"}>{@name || @filer_id}</.link>
    <% else %>
      {@name || "(no cover page)"}
    <% end %>
    """
  end
end
