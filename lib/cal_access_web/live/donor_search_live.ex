defmodule CalAccessWeb.DonorSearchLive do
  use CalAccessWeb, :live_view

  alias CalAccess.Search

  @impl true
  def mount(_params, _session, socket) do
    {:ok,
     socket
     |> assign(:query, "")
     |> assign(:result, nil)}
  end

  @impl true
  def handle_event("search", %{"q" => q}, socket) do
    result =
      if String.trim(q) == "" do
        nil
      else
        safe_search(q)
      end

    {:noreply,
     socket
     |> assign(:query, q)
     |> assign(:result, result)}
  end

  # A failed or timed-out query shows a message instead of crashing the view.
  defp safe_search(q) do
    Search.search(q)
  rescue
    e ->
      require Logger
      Logger.error("donor search failed for #{inspect(q)}: #{Exception.message(e)}")
      {:error, :failed}
  end

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash}>
      <div class="max-w-2xl mx-auto py-8 space-y-6">
        <h1 class="text-2xl font-semibold">Donor search</h1>

        <form phx-change="search" phx-submit="search" id="donor-search-form">
          <input
            type="search"
            name="q"
            id="donor-search-input"
            value={@query}
            placeholder="Search donor name (e.g. frank nelson)"
            autocomplete="off"
            class="input input-bordered w-full"
          />
        </form>

        <div :if={@result == {:error, :too_short}} class="text-sm opacity-70">
          Type at least 3 characters
        </div>

        <div :if={@result == {:error, :failed}} class="alert alert-warning text-sm" id="search-error">
          The search did not finish. Try again, or add more of the name to narrow it.
        </div>

        <div :if={match?({:ok, %{groups: []}}, @result)} class="text-sm opacity-70">
          No matches
        </div>

        <div :if={match?({:ok, %{groups: [_ | _]}}, @result)} class="space-y-6" id="donor-groups">
          <div
            :for={group <- elem(@result, 1).groups}
            class="border rounded p-4 space-y-3"
            id={"group-#{group.naml}-#{group.namf}-#{group.city}-#{group.employer}"}
          >
            <div>
              <div class="font-semibold">
                {group.namf} {group.naml}
                <span :if={group.ambiguous?} class="text-sm font-normal opacity-70">
                  (same name, may be different people)
                </span>
              </div>
              <div class="text-sm opacity-70">
                {group.city} &middot; {group.employer}
              </div>
            </div>

            <div class="text-sm font-medium">
              Subtotal (reliable gifts): ${group.clean_total}
            </div>

            <ul class="list-disc list-inside text-sm space-y-1">
              <li :for={gift <- group.clean_gifts}>
                ${gift.amount} on {gift.rcpt_date} to <.recipient gift={gift} /> —
                <.link href={gift.pdf_url} target="_blank" class="link">PDF</.link>
              </li>
            </ul>

            <div :if={group.flagged_gifts != []} class="space-y-1">
              <div class="text-sm font-medium opacity-70">Flagged — not counted above</div>
              <ul class="list-disc list-inside text-sm space-y-1 opacity-70">
                <li :for={gift <- group.flagged_gifts}>
                  ${gift.amount} on {gift.rcpt_date} to <.recipient gift={gift} />
                  ({gift.flag_label}) —
                  <.link href={gift.pdf_url} target="_blank" class="link">PDF</.link>
                </li>
              </ul>
            </div>
          </div>
        </div>

        <div :if={match?({:ok, %{truncated: true}}, @result)} class="text-sm opacity-70">
          More than 50 matches — narrow your search
        </div>
      </div>
    </Layouts.app>
    """
  end

  defp recipient(assigns) do
    ~H"""
    <%= if @gift.recipient_filer_id do %>
      <.link navigate={~p"/committees/#{@gift.recipient_filer_id}"} class="link">{@gift.recipient}</.link>
    <% else %>
      {@gift.recipient}
    <% end %>
    """
  end
end
