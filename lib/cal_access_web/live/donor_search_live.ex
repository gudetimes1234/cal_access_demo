defmodule CalAccessWeb.DonorSearchLive do
  use CalAccessWeb, :live_view

  alias CalAccess.Search
  alias CalAccess.Explore
  import CalAccessWeb.HomeLists
  import CalAccessWeb.Format, only: [money: 1, count: 1]

  @min_query_length 3

  @impl true
  def mount(params, _session, socket) do
    q = Map.get(params, "q", "")

    socket =
      socket
      |> assign(:query, q)
      |> assign(:result, nil)
      |> assign(:searching, false)
      |> assign(:home, :loading)
      |> start_home_lists()

    socket =
      if String.trim(q) != "" do
        {:noreply, socket} = handle_event("search", %{"q" => q}, socket)
        socket
      else
        socket
      end

    {:ok, socket}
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
  def handle_async(:home, {:ok, home}, socket) do
    {:noreply, assign(socket, :home, home)}
  end

  def handle_async(:home, {:exit, reason}, socket) do
    require Logger
    Logger.error("home lists failed: #{inspect(reason)}")
    {:noreply, assign(socket, :home, nil)}
  end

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
  # The lists are loaded after the first render, so a visitor on a freshly
  # woken machine sees the page (and can type) while the file is still cold.
  # The dead render shows "Loading…"; the connected one fills in.
  defp start_home_lists(socket) do
    if connected?(socket) do
      start_async(socket, :home, fn ->
        %{
          fights: CalAccess.BallotMeasures.biggest_fights(5),
          donors: Explore.top_donors(10),
          committees: Explore.top_committees(10),
          gifts: Explore.biggest_gifts(10),
          measures: measures_for_home()
        }
      end)
    else
      socket
    end
  end

  defp measures_for_home do
    CalAccess.BallotMeasures.grouped()
    |> Enum.take(12)
    |> Enum.map(fn g ->
      %{
        key: g.key,
        label: if(g.kind == "prop", do: g.label, else: "#{g.label} · #{g.place}"),
        official_title: g.official_title,
        committees: g.committees_n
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
    assigns =
      assigns
      |> assign(:stats, CalAccess.Meta.home_stats())
      |> assign(:data_as_of_nice, format_date_as_of(CalAccess.Meta.data_as_of()))

    ~H"""
    <Layouts.app flash={@flash} nav={:home} full_width>
      <section class="ca-hero">
        <div class="ca-hero-inner">
          <h1>Who funds California politics?</h1>
          <p style="margin:16px 0 28px;font-size:20px;line-height:1.45;max-width:620px">
            Look up who gives money, who gets it, and what they spend it on. Every number links to the original filing.
          </p>
          <form phx-change="search" phx-submit="search" id="donor-search-form" class="ca-hero-search">
            <label for="donor-search-input" class="sr-only">Search donors, committees or candidates</label>
            <input
              type="search"
              name="q"
              id="donor-search-input"
              value={@query}
              placeholder="Search a donor, committee or candidate"
              autocomplete="off"
              phx-hook="SearchOnConnect"
              phx-debounce="300"
            />
            <button type="submit">Search</button>
          </form>
          <div class="ca-hero-actions">
            <.link navigate={~p"/candidates"}>Look up a politician</.link>
            <.link navigate={~p"/measures"}>Follow a ballot measure</.link>
            <.link navigate={~p"/donors"}>See the biggest donors</.link>
            <.link href={~p"/surprise"}>Surprise me</.link>
          </div>
        </div>
      </section>

      <dl class="ca-stats">
        <div>
          <dt>Gifts you can search</dt><dd>{count(@stats.gifts)}</dd>
        </div>
        <div>
          <dt>Match what committees reported</dt><dd>{@stats.match_rate}</dd>
        </div>
        <div>
          <dt>Years covered</dt><dd>2023 to 2024</dd>
        </div>
        <div :if={@data_as_of_nice}>
          <dt>State data from</dt><dd>{@data_as_of_nice}</dd>
        </div>
      </dl>

      <div
        :if={@query == "" && @home == :loading}
        style="padding:24px 40px;color:var(--ca-muted)"
        id="home-lists-loading"
      >
        Loading the lists…
      </div>
      <.home_lists
        :if={@query == "" && is_map(@home)}
        fights={@home.fights}
        donors={@home.donors}
        committees={@home.committees}
        gifts={@home.gifts}
        measures={@home.measures}
      />
      <div
        :if={@query == "" && is_nil(@home)}
        style="padding:24px 40px;color:var(--ca-muted)"
        id="home-lists-error"
      >
        The browse lists did not load. Try again.
      </div>

      <div style="padding:0 40px" class="max-w-3xl">
        <div :if={@searching} style="color:var(--ca-muted)" id="search-status">
          Searching…
        </div>

        <div :if={!@searching && @result == {:error, :too_short}} style="color:var(--ca-muted)">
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

        <div :if={!@searching && match?({:ok, %{groups: []}}, @result)} style="color:var(--ca-muted)">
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
                  <.link navigate={~p"/donors/#{group.group_id}"}>{group.namf} {group.naml}</.link>
                <% else %>
                  {group.namf} {group.naml}
                <% end %>
                <span :if={group.ambiguous?} class="text-sm font-normal" style="color:var(--ca-muted)">
                  (same name, may be different people)
                </span>
              </div>
              <div class="text-sm" style="color:var(--ca-muted)">
                <.link :if={group.city} navigate={~p"/donors?city=#{group.city}"}>{group.city}</.link>
                <span :if={group.city && group.employer}>&middot;</span>
                <.link :if={group.employer} navigate={~p"/donors?employer=#{group.employer}"}>{group.employer}</.link>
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
                  style="color:var(--ca-muted)"
                  title="This date falls outside the filing's own reporting period. Shown as filed."
                >
                  (may be a typo)
                </span>
                to <.recipient gift={gift} /> — <.link href={gift.pdf_url} target="_blank">PDF</.link>
              </li>
            </ul>

            <div :if={group.flagged_gifts != []} class="space-y-1">
              <div class="text-sm font-medium" style="color:var(--ca-muted)">
                Flagged — not counted above
              </div>
              <ul class="list-disc list-inside text-sm space-y-1" style="color:var(--ca-muted)">
                <li :for={gift <- group.flagged_gifts}>
                  {money(gift.amount)} on {gift.rcpt_date}
                  <span :if={gift.date_may_be_typo} style="color:var(--ca-muted)">
                    (may be a typo)
                  </span>
                  to <.recipient gift={gift} /> ({gift.flag_label}) —
                  <.link href={gift.pdf_url} target="_blank">PDF</.link>
                </li>
              </ul>
            </div>
          </div>
        </div>

        <div
          :if={!@searching && match?({:ok, %{truncated: true}}, @result)}
          style="color:var(--ca-muted)"
        >
          More than 50 matches — showing the 50 largest
        </div>
      </div>
      <div style="height:24px"></div>
    </Layouts.app>
    """
  end

  @months ~w(Jan Feb Mar Apr May Jun Jul Aug Sep Oct Nov Dec)

  defp format_date_as_of(nil), do: nil

  defp format_date_as_of(iso) do
    case Date.from_iso8601(iso) do
      {:ok, d} -> "#{Enum.at(@months, d.month - 1)} #{d.day}, #{d.year}"
      _ -> iso
    end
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
