defmodule CalAccessWeb.CandidateLive do
  use CalAccessWeb, :live_view

  alias CalAccess.Candidates
  alias CalAccess.FilingHistory
  import CalAccessWeb.FilingHistoryComponents

  @impl true
  def mount(%{"filer_id" => filer_id}, _session, socket) do
    result =
      try do
        Candidates.get(filer_id)
      rescue
        e ->
          require Logger
          Logger.error("candidate page failed for #{filer_id}: #{Exception.message(e)}")
          {:error, :failed}
      end

    {:ok,
     socket
     |> assign(:filer_id, filer_id)
     |> assign(:noindex, true)
     |> assign(:result, result)
     |> assign_filing_history(result, filer_id, 1)}
  end

  @impl true
  def handle_event("filing_history_page", %{"page" => page}, socket) do
    {:noreply,
     assign_filing_history(
       socket,
       socket.assigns.result,
       socket.assigns.filer_id,
       String.to_integer(page)
     )}
  end

  defp assign_filing_history(socket, {:ok, _}, filer_id, page) do
    assign(socket, :filing_history, FilingHistory.for_filer(filer_id, page))
  end

  defp assign_filing_history(socket, _, _filer_id, _page), do: socket

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} nav={:candidates} full_width>
      <main style="padding:28px 40px 56px;max-width:860px" id="candidate-page">
        <div :if={@result == {:error, :not_found}} style="color:var(--ca-muted)">
          No candidate found for filer {@filer_id}
        </div>

        <div
          :if={@result == {:error, :failed}}
          class="alert alert-warning text-sm"
          id="candidate-error"
        >
          This page did not load. Reload to try again.
          <.link navigate={~p"/candidates"} class="link">Back to candidate search</.link>
        </div>

        <div :if={match?({:ok, _}, @result)}>
          {render_candidate(assigns)}
        </div>
      </main>
    </Layouts.app>
    """
  end

  defp render_candidate(assigns) do
    {:ok, c} = assigns.result
    assigns = assign(assigns, :c, c)

    ~H"""
    <div class="space-y-8">
      <div>
        <.link navigate={~p"/candidates"} class="link text-sm">&larr; back to candidate search</.link>
        <h1 class="text-2xl font-semibold mt-1" id="candidate-name">{@c.name}</h1>
        <div class="text-sm opacity-70">Filer ID {@c.filer_id}</div>
        <div class="text-sm bg-base-200 rounded p-2 mt-2">
          not yet checked against official filings
        </div>
      </div>

      <section id="candidate-attrs" class="text-sm space-y-1">
        <div>Office: {@c.office}</div>
        <div>Party: {@c.party}</div>
        <div>District: {@c.district}</div>
        <div :if={@c.session_id}>Session: {@c.session_id}</div>
      </section>

      <section id="candidate-committees" class="space-y-3">
        <h2 class="text-lg font-semibold">Committees</h2>

        <div :if={@c.committees == []} class="text-sm opacity-70">
          No committee link found for this candidate
        </div>

        <div :for={com <- @c.committees} class="border rounded p-3 text-sm space-y-1">
          <div class="font-medium">
            <.link navigate={~p"/committees/#{com.filer_id}"} class="link">{com.name}</.link>
          </div>
          <div class="opacity-70">
            {com.link_desc} — {if com.active, do: "active", else: "terminated"}
            <span :if={com.session_id}>— session {com.session_id}</span>
          </div>
          <div class="font-medium">
            Itemized gifts we loaded, 2023-2024: {money(com.gift_total)}
          </div>
        </div>
      </section>

      <section id="candidate-filings" class="space-y-3">
        <h2 class="text-lg font-semibold">Filings since 2015</h2>
        <.filing_list rows={@filing_history.rows} paging={@filing_history} />
      </section>
    </div>
    """
  end
end
