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
    assign(socket, result: result, name: name)
  end

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash}>
      <div class="max-w-4xl mx-auto py-8 space-y-6" id="filing-history-page">
        <div>
          <.link navigate={~p"/committees/#{@filer_id}"} class="link text-sm">
            &larr; back to committee page
          </.link>
          <h1 class="text-2xl font-semibold mt-1" id="filing-history-name">
            {@name || "Filer #{@filer_id}"}
          </h1>
          <div class="text-sm opacity-70">
            Filings since 2015 ({@result.total_count}); older ones on
            cal-access.sos.ca.gov — not yet checked against official filings
          </div>
        </div>

        <.filing_list rows={@result.rows} paging={@result} />
      </div>
    </Layouts.app>
    """
  end
end
