defmodule CalAccessWeb.FilingHistoryLive do
  use CalAccessWeb, :live_view

  alias CalAccess.FilerRegistry
  alias CalAccess.FilingHistory
  import CalAccessWeb.FilingHistoryComponents

  @impl true
  def mount(%{"filer_id" => filer_id}, _session, socket) do
    {:ok,
     socket
     |> assign(:filer_id, filer_id)
     |> assign(:noindex, true)
     |> load(1)}
  end

  @impl true
  def handle_event("filing_history_page", %{"page" => page}, socket) do
    {:noreply, load(socket, String.to_integer(page))}
  end

  defp load(socket, page) do
    result = FilingHistory.for_filer(socket.assigns.filer_id, page)
    name = FilerRegistry.name(socket.assigns.filer_id)
    assign(socket, result: result, name: name, failed: false)
  rescue
    e ->
      require Logger

      Logger.error(
        "filing history failed for #{socket.assigns.filer_id}: #{Exception.message(e)}"
      )

      assign(socket, result: nil, name: nil, failed: true)
  end

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} full_width>
      <main style="padding:28px 40px 56px;max-width:980px" id="filing-history-page">
        <div :if={@failed} class="alert alert-warning text-sm" id="filing-history-error">
          This page did not load. Reload to try again.
          <.link navigate={~p"/"}>Back to donor search</.link>
        </div>
        <div :if={!@failed}>
          <.link navigate={~p"/committees/#{@filer_id}"} style="font-size:14px">
            &larr; back to committee page
          </.link>
          <h1
            style="margin:4px 0 6px;font-size:28px;font-weight:800;color:var(--ca-navy)"
            id="filing-history-name"
          >
            {@name || "Filer #{@filer_id}"}
          </h1>
          <div style="color:var(--ca-muted);margin-bottom:20px">
            Filings since 2015 ({@result.total_count}); older ones on
            cal-access.sos.ca.gov — not yet checked against official filings
          </div>
        </div>

        <.filing_list :if={!@failed} rows={@result.rows} paging={@result} />
      </main>
    </Layouts.app>
    """
  end
end
