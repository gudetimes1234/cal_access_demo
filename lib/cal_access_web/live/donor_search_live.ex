defmodule CalAccessWeb.DonorSearchLive do
  use CalAccessWeb, :live_view

  alias CalAccess.Search
  alias CalAccess.Explore
  import CalAccessWeb.HomeLists

  @min_query_length 3

  @impl true
  def mount(_params, _session, socket) do
    {:ok,
     socket
     |> assign(:query, "")
     |> assign(:result, nil)
     |> assign(:searching, false)
     |> assign_home_lists()}
  end

  @impl true
  def handle_event("retry", _params, socket) do
    handle_event("search", %{"q" => socket.assigns.query}, socket)
  end

  def handle_event("search", %{"q" => q}, socket) do
    trimmed = String.trim(q)

    cond do
      trimmed == "" ->
        {:noreply,
         socket |> assign(:query, q) |> assign(:result, nil) |> assign(:searching, false)}

      String.length(trimmed) < @min_query_length ->
        {:noreply,
         socket
         |> assign(:query, q)
         |> assign(:result, {:error, :too_short})
         |> assign(:searching, false)}

      true ->
        {:noreply,
         socket
         |> assign(:query, q)
         |> assign(:searching, true)
         |> start_async(:search, fn -> safe_search(trimmed) end)}
    end
  end

  @impl true
  def handle_async(:search, {:ok, result}, socket) do
    {:noreply, socket |> assign(:result, result) |> assign(:searching, false)}
  end

  # `start_async/3` cancels the previous task for the same key the moment
  # a new one starts -- normal while someone is still typing, not a crash.
  # Only a reason other than :killed means the query itself blew up.
  def handle_async(:search, {:exit, :killed}, socket) do
    {:noreply, socket}
  end

  def handle_async(:search, {:exit, reason}, socket) do
    require Logger
    Logger.error("donor search task exited: #{inspect(reason)}")
    {:noreply, socket |> assign(:result, {:error, :failed}) |> assign(:searching, false)}
  end

  # A failed or timed-out query shows a message instead of crashing the
  # view. Logs its own wall-clock time -- how else would we know whether a
  # slow page was the query or everything around it?
  defp assign_home_lists(socket) do
    assign(socket, :home, %{
      donors: Explore.top_donors(10),
      committees: Explore.top_committees(10),
      gifts: Explore.biggest_gifts(10),
      measures: measures_for_home()
    })
  rescue
    e ->
      require Logger
      Logger.error("home lists failed: #{Exception.message(e)}")
      assign(socket, :home, nil)
  end

  defp measures_for_home do
    CalAccess.BallotMeasures.grouped()
    |> Enum.take(10)
    |> Enum.map(fn g ->
      %{
        anchor: "measure-" <> String.replace(g.key, ~r/[^A-Za-z0-9]/, "-"),
        label: "Measure #{g.number} · #{g.place} · election #{g.election}",
        committees: length(g.committees)
      }
    end)
  end

  defp safe_search(q) do
    require Logger
    {us, result} = :timer.tc(fn -> Search.search(q) end)
    Logger.info("donor search #{inspect(q)} took #{Float.round(us / 1000, 1)} ms")
    result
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
            phx-hook="SearchOnConnect"
            phx-debounce="300"
            class="input input-bordered w-full"
          />
        </form>

        <.home_lists
          :if={@query == "" && @home}
          donors={@home.donors}
          committees={@home.committees}
          gifts={@home.gifts}
          measures={@home.measures}
        />
        <div :if={@query == "" && is_nil(@home)} class="text-sm opacity-70" id="home-lists-error">
          The browse lists did not load. Try again.
        </div>

        <div :if={@searching} class="text-sm opacity-70" id="search-status">
          Searching…
        </div>

        <div :if={!@searching && @result == {:error, :too_short}} class="text-sm opacity-70">
          Type at least 3 characters
        </div>

        <div
          :if={!@searching && @result == {:error, :failed}}
          class="alert alert-warning text-sm"
          id="search-error"
        >
          The search did not finish.
          <button type="button" phx-click="retry" class="btn btn-xs ml-2" id="search-retry">Try again</button>
          Or add more of the name to narrow it.
        </div>

        <div :if={!@searching && match?({:ok, %{groups: []}}, @result)} class="text-sm opacity-70">
          No matches
        </div>

        <div
          :if={!@searching && match?({:ok, %{groups: [_ | _]}}, @result)}
          class="space-y-6"
          id="donor-groups"
        >
          <div
            :for={group <- elem(@result, 1).groups}
            class="border rounded p-4 space-y-3"
            id={"group-#{group.naml}-#{group.namf}-#{group.city}-#{group.employer}"}
          >
            <div>
              <div class="font-semibold">
                <%= if group.group_id do %>
                  <.link navigate={~p"/donors/#{group.group_id}"} class="link">{group.namf} {group.naml}</.link>
                <% else %>
                  {group.namf} {group.naml}
                <% end %>
                <span :if={group.ambiguous?} class="text-sm font-normal opacity-70">
                  (same name, may be different people)
                </span>
              </div>
              <div class="text-sm opacity-70">
                <.link :if={group.city} navigate={~p"/donors?city=#{group.city}"} class="link">{group.city}</.link>
                <span :if={group.city && group.employer}>&middot;</span>
                <.link
                  :if={group.employer}
                  navigate={~p"/donors?employer=#{group.employer}"}
                  class="link"
                >{group.employer}</.link>
              </div>
            </div>

            <div class="text-sm font-medium">
              Subtotal: {money(group.clean_total)}
            </div>

            <ul class="list-disc list-inside text-sm space-y-1">
              <li :for={gift <- group.clean_gifts}>
                {money(gift.amount)} on {gift.rcpt_date}
                <span
                  :if={gift.date_may_be_typo}
                  class="opacity-70"
                  title="This date falls outside the filing's own reporting period. Shown as filed."
                >
                  (may be a typo)
                </span>
                to <.recipient gift={gift} /> —
                <.link href={gift.pdf_url} target="_blank" class="link">PDF</.link>
              </li>
            </ul>

            <div :if={group.flagged_gifts != []} class="space-y-1">
              <div class="text-sm font-medium opacity-70">Flagged — not counted above</div>
              <ul class="list-disc list-inside text-sm space-y-1 opacity-70">
                <li :for={gift <- group.flagged_gifts}>
                  {money(gift.amount)} on {gift.rcpt_date}
                  <span :if={gift.date_may_be_typo} class="opacity-70">
                    (may be a typo)
                  </span>
                  to <.recipient gift={gift} /> ({gift.flag_label}) —
                  <.link href={gift.pdf_url} target="_blank" class="link">PDF</.link>
                </li>
              </ul>
            </div>
          </div>
        </div>

        <div
          :if={!@searching && match?({:ok, %{truncated: true}}, @result)}
          class="text-sm opacity-70"
        >
          More than 50 matches — showing the 50 largest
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
