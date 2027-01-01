defmodule CalAccessWeb.CommitteeLive do
  use CalAccessWeb, :live_view

  alias CalAccess.Filers
  alias CalAccess.FilingHistory
  alias CalAccess.MoneyOut
  import CalAccessWeb.FilingHistoryComponents

  @impl true
  def mount(%{"filer_id" => filer_id}, _session, socket) do
    {:ok,
     socket
     |> assign(:filer_id, filer_id)
     |> assign(:noindex, true)
     |> load(1, 1)
     |> load_filing_history(1)
     |> load_money_out(1, 1, 1)}
  end

  @impl true
  def handle_event("gifts_page", %{"page" => page}, socket) do
    {:noreply, load(socket, String.to_integer(page), socket.assigns.result |> filings_page())}
  end

  def handle_event("filings_page", %{"page" => page}, socket) do
    {:noreply, load(socket, socket.assigns.result |> gifts_page(), String.to_integer(page))}
  end

  # "Filing history" section (docs/sections/30_filing_history): every
  # filing this committee has submitted, separate from the gift-filings
  # block above, which only covers Schedule A/C SMRY totals.
  def handle_event("filing_history_page", %{"page" => page}, socket) do
    {:noreply, load_filing_history(socket, String.to_integer(page))}
  end

  def handle_event("spending_page", %{"page" => page}, socket) do
    {:noreply,
     load_money_out(
       socket,
       String.to_integer(page),
       socket.assigns.contributions_made.page,
       socket.assigns.cash_on_hand.page
     )}
  end

  def handle_event("contributions_made_page", %{"page" => page}, socket) do
    {:noreply,
     load_money_out(
       socket,
       socket.assigns.spending.page,
       String.to_integer(page),
       socket.assigns.cash_on_hand.page
     )}
  end

  def handle_event("cash_on_hand_page", %{"page" => page}, socket) do
    {:noreply,
     load_money_out(
       socket,
       socket.assigns.spending.page,
       socket.assigns.contributions_made.page,
       String.to_integer(page)
     )}
  end

  defp load_filing_history(socket, page) do
    assign(socket, :filing_history, FilingHistory.for_filer(socket.assigns.filer_id, page))
  end

  defp gifts_page({:ok, c}), do: c.gifts.page
  defp gifts_page(_), do: 1
  defp filings_page({:ok, c}), do: c.filings.page
  defp filings_page(_), do: 1

  defp load(socket, gifts_page, filings_page) do
    result =
      try do
        Filers.committee(socket.assigns.filer_id,
          gifts_page: gifts_page,
          filings_page: filings_page
        )
      rescue
        e ->
          require Logger

          Logger.error(
            "committee page failed for #{socket.assigns.filer_id}: #{Exception.message(e)}"
          )

          {:error, :failed}
      end

    controlling_candidate =
      try do
        CalAccess.Candidates.controlling_candidate(socket.assigns.filer_id)
      rescue
        _ -> nil
      end

    socket |> assign(:result, result) |> assign(:controlling_candidate, controlling_candidate)
  end

  # Money out: spending, contributions made, cash on hand. Loaded
  # independently of Filers.committee/2 above -- see CalAccess.MoneyOut's
  # moduledoc for why it never joins against `filings`.
  defp load_money_out(socket, spending_page, contributions_made_page, cash_on_hand_page) do
    filer_id = socket.assigns.filer_id

    try do
      socket
      |> assign(:spending, MoneyOut.spending(filer_id, spending_page))
      |> assign(
        :contributions_made,
        MoneyOut.contributions_made(filer_id, contributions_made_page)
      )
      |> assign(:cash_on_hand, MoneyOut.cash_on_hand(filer_id, cash_on_hand_page))
      |> assign(:schedule_d_totals, MoneyOut.schedule_d_totals(filer_id))
      |> assign(:measures, CalAccess.BallotMeasures.for_filer(filer_id))
    rescue
      e ->
        require Logger
        Logger.error("money out failed for #{filer_id}: #{Exception.message(e)}")

        socket
        |> assign(:spending, nil)
        |> assign(:contributions_made, nil)
        |> assign(:cash_on_hand, nil)
        |> assign(:schedule_d_totals, [])
        |> assign(:measures, [])
    end
  end

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash}>
      <div class="max-w-3xl mx-auto py-8 space-y-6" id="committee-page">
        <div :if={@result == {:error, :not_found}} class="text-sm opacity-70">
          No committee found for filer {@filer_id}
        </div>

        <div
          :if={@result == {:error, :failed}}
          class="alert alert-warning text-sm"
          id="committee-error"
        >
          This page did not load. Reload to try again.
          <.link navigate={~p"/"} class="link">Back to donor search</.link>
        </div>

        <div :if={match?({:ok, _}, @result)}>
          {render_committee(assigns)}
        </div>
      </div>
    </Layouts.app>
    """
  end

  defp render_committee(assigns) do
    {:ok, c} = assigns.result
    assigns = assign(assigns, :c, c)

    ~H"""
    <div class="space-y-8">
      <div>
        <.link navigate={~p"/"} class="link text-sm">&larr; back to donor search</.link>
        <h1 class="text-2xl font-semibold mt-1" id="committee-name">{@c.name}</h1>
        <div class="text-sm opacity-70">Filer ID {@c.filer_id}</div>
        <div :if={@controlling_candidate} class="text-sm" id="committee-controlling-candidate">
          Controlled by candidate:
          <.link navigate={~p"/candidates/#{@controlling_candidate.filer_id}"} class="link">
            {@controlling_candidate.name}
          </.link>
        </div>
      </div>

      <div :if={@measures != []} class="text-sm border rounded p-3 space-y-1" id="committee-measures">
        <div class="font-medium">Ballot measures this committee named on its cover pages</div>
        <ul class="list-disc list-inside">
          <li :for={m <- @measures}>
            <.link :if={m.key} navigate={~p"/measures/#{m.key}"} class="link font-medium">{m.label}</.link>
            <span :if={m.key && m.official_title}>{m.official_title}</span>
            <span :if={m.key}> — </span>
            <span :if={m.source != "committee name"}>
              <span :if={m.number && !m.key}>No. {m.number} · </span>“{m.name || "(no name given)"}”<span :if={
                m.place
              }> · {m.place}</span>
              <span :if={m.election}> · election {m.election}</span>
            </span>
            <span :if={m.source == "committee name"} class="opacity-70">(from this committee's own name)</span>
            — {m.stance}
          </li>
        </ul>
        <div class="opacity-70">
          As written by the committee.
          <.link navigate={~p"/measures"} class="link">All measures</.link>
        </div>
      </div>

      <nav id="committee-summary" class="text-sm border rounded p-3 space-y-1">
        <div class="font-medium">On this page</div>
        <div class="flex flex-wrap gap-x-4 gap-y-1">
          <a :if={@spending} href="#committee-spending" class="link">
            Spending ({@spending.total_count})
          </a>
          <a :if={@contributions_made} href="#committee-contributions-made" class="link">
            Contributions made ({@contributions_made.total_count})
          </a>
          <a :if={@cash_on_hand} href="#committee-cash-on-hand" class="link">
            Cash on hand ({@cash_on_hand.total_count} filings)
          </a>
          <a href="#committee-filings" class="link">Filings ({@c.filings.total_count})</a>
          <a href="#committee-gifts" class="link">Itemized gifts ({@c.gifts.total_clean_count})</a>
          <a href="#committee-filing-history" class="link">
            Filing history ({@filing_history.total_count})
          </a>
          <a href="#committee-late-filings" class="link">Late filings</a>
        </div>
        <div class="opacity-70">
          10 rows per section; use the page links under each section for more.
        </div>
      </nav>

      <section id="committee-spending" class="space-y-3">
        {render_spending(assigns)}
      </section>

      <section id="committee-contributions-made" class="space-y-3">
        {render_contributions_made(assigns)}
      </section>

      <section id="committee-cash-on-hand" class="space-y-3">
        {render_cash_on_hand(assigns)}
      </section>

      <section id="committee-filings" class="space-y-3">
        <h2 class="text-lg font-semibold">Filings</h2>
        <div :for={f <- @c.filings.rows} class="border rounded p-3 text-sm space-y-1">
          <div class="font-medium">
            {f.form_type} — filed {f.rpt_date}
            <span :if={f.from_date && f.thru_date} class="opacity-70">
              (period {f.from_date} to {f.thru_date})
            </span>
            — <.link href={f.pdf_url} target="_blank" class="link">PDF</.link>
          </div>
          <div :if={f.smry}>
            <div>
              Schedule A (monetary): itemized {money(f.smry.monetary.itemized)}, unitemized {money(
                f.smry.monetary.unitemized
              )}, total {money(f.smry.monetary.total)}
            </div>
            <div>
              Schedule C (nonmonetary): itemized {money(f.smry.nonmonetary.itemized)}, unitemized {money(
                f.smry.nonmonetary.unitemized
              )}, total {money(f.smry.nonmonetary.total)}
            </div>
            <div class="font-medium">
              Total contributions (as reported): {money(f.smry.combined_total)}
            </div>
          </div>
          <div :if={!f.smry} class="opacity-70">No SMRY totals reported for this filing</div>
        </div>

        <.pager page={@c.filings.page} total_pages={@c.filings.total_pages} event="filings_page" />
      </section>

      <section id="committee-gifts" class="space-y-3">
        <h2 class="text-lg font-semibold">Itemized gifts we loaded, 2023-2024</h2>
        <div :if={@c.gifts.total_clean_count > 0} class="text-sm font-medium">
          Sum: {money(@c.gifts.clean_total)} ({@c.gifts.total_clean_count} gifts) — our itemized sum, not the
          committee's reported total (see Filings above for that)
        </div>
        <div
          :if={@c.gifts.total_clean_count == 0 and @c.gifts.flagged == []}
          class="text-sm opacity-70"
        >
          No gifts loaded for 2023-2024
        </div>

        <ul class="list-disc list-inside text-sm space-y-1" id="committee-gift-list">
          <li :for={g <- @c.gifts.clean}>
            {money(g.amount)} on {g.rcpt_date}
            <span
              :if={g.date_may_be_typo}
              class="opacity-70"
              title="This date falls outside the filing's own reporting period. Shown as filed."
            >
              (may be a typo)
            </span>
            from <.donor_link gift={g} /> —
            <.link href={g.pdf_url} target="_blank" class="link">PDF</.link>
          </li>
        </ul>

        <div :if={@c.gifts.flagged != []} class="space-y-1">
          <div class="text-sm font-medium opacity-70">Flagged — not counted above</div>
          <ul class="list-disc list-inside text-sm space-y-1 opacity-70">
            <li :for={g <- @c.gifts.flagged}>
              {money(g.amount)} on {g.rcpt_date}
              <span :if={g.date_may_be_typo} class="opacity-70">
                (may be a typo)
              </span>
              from <.donor_link gift={g} /> ({g.flag_label}) —
              <.link href={g.pdf_url} target="_blank" class="link">PDF</.link>
            </li>
          </ul>
        </div>

        <.pager page={@c.gifts.page} total_pages={@c.gifts.total_pages} event="gifts_page" />
      </section>

      <section id="committee-filing-history" class="space-y-3">
        <h2 class="text-lg font-semibold">Filing history</h2>
        <div class="text-sm opacity-70">
          Filings since 2015 ({@filing_history.total_count}); older ones on
          cal-access.sos.ca.gov — not yet checked against official filings.
          <.link navigate={~p"/filings/#{@c.filer_id}"} class="link">Full list</.link>
        </div>
        <.filing_list rows={@filing_history.rows} paging={@filing_history} />
      </section>

      <.live_component
        module={CalAccessWeb.LateFilingsComponents}
        id="late-filings"
        filer_id={@c.filer_id}
      />
    </div>
    """
  end

  # "not yet checked against official filings" labels every number this
  # section computes (docs/sections.md).
  defp render_spending(assigns) do
    ~H"""
    <div :if={@spending}>
      <h2 class="text-lg font-semibold">Spending</h2>
      <div :if={@spending.total_count > 0} class="text-sm font-medium">
        Sum: {money(@spending.sum)} ({@spending.total_count} payments) — itemized payments we
        loaded, 2023-2024, not yet checked against official filings
      </div>

      <div :if={@spending.rows == []} class="text-sm opacity-70">
        No spending loaded for 2023-2024
      </div>

      <ul class="list-disc list-inside text-sm space-y-1" id="committee-spending-list">
        <li :for={p <- @spending.rows}>
          {money(p.amount)} <span :if={p.expn_date}>on {p.expn_date} </span>to {p.payee}
          <span :if={p.city}>({p.city}, {p.state})</span>
          <span :if={p.expn_code_label}>— {p.expn_code_label}</span>
          — <.link href={p.pdf_url} target="_blank" class="link">PDF</.link>
        </li>
      </ul>

      <.pager page={@spending.page} total_pages={@spending.total_pages} event="spending_page" />

      <div :if={@spending.agent_rows != []} class="space-y-1">
        <div class="text-sm font-medium opacity-70">
          Payments by agent (Schedule G) — detail, not added to the sum above (may already be
          part of a Schedule E payment), not yet checked against official filings
        </div>
        <ul class="list-disc list-inside text-sm space-y-1 opacity-70">
          <li :for={p <- @spending.agent_rows}>
            {money(p.amount)} <span :if={p.expn_date}>on {p.expn_date} </span>to {p.payee} —
            <.link href={p.pdf_url} target="_blank" class="link">PDF</.link>
          </li>
        </ul>
      </div>
    </div>
    """
  end

  defp render_contributions_made(assigns) do
    ~H"""
    <div :if={@contributions_made}>
      <h2 class="text-lg font-semibold">Contributions made</h2>
      <div :if={@contributions_made.total_count > 0} class="text-sm font-medium">
        Sum: {money(@contributions_made.sum)} ({@contributions_made.total_count} payments) —
        Schedule D payments we loaded, 2023-2024, not yet checked against official filings
      </div>

      <div :if={@contributions_made.rows == []} class="text-sm opacity-70">
        No contributions made loaded for 2023-2024
      </div>

      <ul class="list-disc list-inside text-sm space-y-1" id="committee-contributions-made-list">
        <li :for={c <- @contributions_made.rows}>
          {money(c.amount)} <span :if={c.expn_date}>on {c.expn_date} </span>to {c.recipient}
          <span :if={c.support_oppose}>({c.support_oppose})</span>
          <span :if={c.recipient_cmte_id}>
            —
            <.link navigate={~p"/committees/#{c.recipient_cmte_id}"} class="link">committee page</.link>
          </span>
          — <.link href={c.pdf_url} target="_blank" class="link">PDF</.link>
        </li>
      </ul>

      <.pager
        page={@contributions_made.page}
        total_pages={@contributions_made.total_pages}
        event="contributions_made_page"
      />

      <div :if={@schedule_d_totals != []} class="space-y-2" id="committee-schedule-d-reported">
        <h3 class="font-medium text-sm">Schedule D as reported, per filing</h3>
        <div class="text-sm opacity-70">
          The committee's own Summary Page figures (Schedule D lines 1-3) next to the Schedule D
          rows we loaded for the same filing. Shown side by side, never added together; where they
          differ, the filing's own PDF is the reference.
        </div>
        <div :for={t <- @schedule_d_totals} class="border rounded p-3 text-sm space-y-1">
          <div class="font-medium">
            Filed {t.rpt_date}
            <span :if={t.from_date && t.thru_date} class="opacity-70">
              (period {t.from_date} to {t.thru_date})
            </span>
            — <.link href={t.pdf_url} target="_blank" class="link">PDF</.link>
          </div>
          <div>
            Reported: itemized {money_or_missing(t.reported_itemized)}, unitemized {money_or_missing(
              t.reported_unitemized
            )}, total {money_or_missing(t.reported_total)}
          </div>
          <div class={[t.matches? && "opacity-70"]}>
            We loaded: {money(t.our_itemized)} ({t.our_row_count} rows)
            <span :if={t.matches?}>— matches the reported itemized line</span>
            <span :if={!t.matches?} class="font-medium">— differs from the reported itemized line</span>
          </div>
        </div>
      </div>
    </div>
    """
  end

  defp render_cash_on_hand(assigns) do
    ~H"""
    <div :if={@cash_on_hand}>
      <h2 class="text-lg font-semibold">Cash on hand</h2>
      <div class="text-sm opacity-70">
        Per filing, as the committee itself reported it — never summed across filings, not yet
        checked against official filings. "Total contributions" here is the committee's own
        Summary Page figure and can include loans received, so it can be a few dollars higher
        than the Itemized gifts sum above, which is Schedule A/C only.
      </div>

      <div :if={@cash_on_hand.rows == []} class="text-sm opacity-70">
        No Form 460 summary totals reported in the filings we loaded
      </div>

      <div :for={f <- @cash_on_hand.rows} class="border rounded p-3 text-sm space-y-1">
        <div class="font-medium">
          Filed {f.rpt_date}
          <span :if={f.from_date && f.thru_date}>(period {f.from_date} to {f.thru_date})</span>
          — <.link href={f.pdf_url} target="_blank" class="link">PDF</.link>
        </div>
        <div>Beginning cash: {money(f.beginning_cash)}</div>
        <div>Cash payments this period: {money(f.cash_payments)}</div>
        <div class="font-medium">Ending cash: {money(f.ending_cash)}</div>
        <div>
          Total contributions: {money(f.contributions_this_period)} this period, {money(
            f.contributions_calendar_year
          )} calendar year to date
        </div>
        <div>
          Total expenditures made: {money(f.expenditures_this_period)} this period, {money(
            f.expenditures_calendar_year
          )} calendar year to date
        </div>
      </div>

      <.pager
        page={@cash_on_hand.page}
        total_pages={@cash_on_hand.total_pages}
        event="cash_on_hand_page"
      />
    </div>
    """
  end

  # "Not reported" beats a false $0.00 (docs/rules.md: never show a zero when
  # the truth is "we don't have this").
  defp money_or_missing(nil), do: "not reported"
  defp money_or_missing(d), do: money(d)

  attr :gift, :map, required: true

  defp donor_link(assigns) do
    ~H"""
    <%= if @gift[:donor_group_id] do %>
      <.link navigate={~p"/donors/#{@gift.donor_group_id}"} class="link">{@gift.donor}</.link>
    <% else %>
      {@gift.donor}
    <% end %>
    """
  end
end
