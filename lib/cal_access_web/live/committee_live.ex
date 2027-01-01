defmodule CalAccessWeb.CommitteeLive do
  use CalAccessWeb, :live_view

  alias CalAccess.Filers
  alias CalAccess.FilingHistory
  import CalAccessWeb.FilingHistoryComponents

  @impl true
  def mount(%{"filer_id" => filer_id}, _session, socket) do
    {:ok,
     socket
     |> assign(:filer_id, filer_id)
     |> assign(:noindex, true)
     |> load(1, 1)
     |> load_filing_history(1)}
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

      <div class="text-sm bg-base-200 rounded p-3">
        Not shown here: spending (expenditures made) and cash on hand. This
        page covers contributions received only.
      </div>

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

        <div :if={@c.filings.total_pages > 1} class="flex gap-2 text-sm">
          <button
            :for={p <- 1..@c.filings.total_pages}
            phx-click="filings_page"
            phx-value-page={p}
            class={["link", p == @c.filings.page && "font-bold"]}
          >
            {p}
          </button>
        </div>
      </section>

      <section id="committee-gifts" class="space-y-3">
        <h2 class="text-lg font-semibold">Itemized gifts we loaded, 2023-2024</h2>
        <div class="text-sm font-medium">
          Sum: {money(@c.gifts.clean_total)} ({@c.gifts.total_clean_count} gifts) — our itemized sum, not the
          committee's reported total (see Filings above for that)
        </div>

        <ul class="list-disc list-inside text-sm space-y-1" id="committee-gift-list">
          <li :for={g <- @c.gifts.clean}>
            {money(g.amount)} on {g.rcpt_date} from {g.donor} —
            <.link href={g.pdf_url} target="_blank" class="link">PDF</.link>
          </li>
        </ul>

        <div :if={@c.gifts.flagged != []} class="space-y-1">
          <div class="text-sm font-medium opacity-70">Flagged — not counted above</div>
          <ul class="list-disc list-inside text-sm space-y-1 opacity-70">
            <li :for={g <- @c.gifts.flagged}>
              {money(g.amount)} on {g.rcpt_date} from {g.donor} ({g.flag_label}) —
              <.link href={g.pdf_url} target="_blank" class="link">PDF</.link>
            </li>
          </ul>
        </div>

        <div :if={@c.gifts.total_pages > 1} class="flex gap-2 text-sm flex-wrap">
          <button
            :for={p <- 1..@c.gifts.total_pages}
            phx-click="gifts_page"
            phx-value-page={p}
            class={["link", p == @c.gifts.page && "font-bold"]}
          >
            {p}
          </button>
        </div>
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
end
