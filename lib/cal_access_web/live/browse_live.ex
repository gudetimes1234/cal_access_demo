defmodule CalAccessWeb.BrowseLive do
  @moduledoc """
  List pages that show results with no typing: /donors, /committees,
  /cities, /employers, /parties. Sort and page live in the URL so a page
  can be shared and the back button works. Filters (city=, employer=) on
  /donors too.
  """
  use CalAccessWeb, :live_view
  alias CalAccess.Explore
  import CalAccessWeb.Format, only: [money: 1]

  @impl true
  def mount(_params, _session, socket), do: {:ok, socket}

  @impl true
  def handle_params(params, _uri, socket) do
    kind = socket.assigns.live_action
    sort = if params["sort"] in ["amount", "name"], do: params["sort"], else: "amount"

    socket =
      socket
      |> assign(:kind, kind)
      |> assign(:sort, sort)
      |> assign(:params, Map.take(params, ["sort", "page", "city", "employer", "party"]))
      |> assign(:error, nil)
      |> load(kind, params)

    {:noreply, socket}
  rescue
    e ->
      require Logger
      Logger.error("browse #{socket.assigns.live_action} failed: #{Exception.message(e)}")

      {:noreply,
       assign(socket,
         error: "This page did not load. Try again.",
         result: nil,
         kind: socket.assigns.live_action,
         sort: "amount",
         params: %{}
       )}
  end

  defp load(socket, :donors, params), do: assign(socket, :result, Explore.donors(params))
  defp load(socket, :committees, params), do: assign(socket, :result, Explore.committees(params))
  defp load(socket, :cities, params), do: assign(socket, :result, Explore.cities(params))
  defp load(socket, :employers, params), do: assign(socket, :result, Explore.employers(params))

  defp load(socket, :parties, %{"party" => party} = params) when party != "" do
    socket
    |> assign(:party, party)
    |> assign(:result, Explore.candidates_of_party(party, params))
  end

  defp load(socket, :parties, _params) do
    socket
    |> assign(:party, nil)
    |> assign(:result, %{rows: Explore.parties(), page: 1, more?: false})
  end

  @impl true
  def handle_event("sort", %{"sort" => sort}, socket) do
    {:noreply,
     push_patch(socket,
       to:
         list_path(
           socket.assigns.kind,
           Map.merge(socket.assigns.params, %{"sort" => sort, "page" => "1"})
         )
     )}
  end

  defp list_path(kind, params) do
    base =
      case kind do
        :donors -> ~p"/donors"
        :committees -> ~p"/committees"
        :cities -> ~p"/cities"
        :employers -> ~p"/employers"
        :parties -> ~p"/parties"
      end

    query = params |> Enum.reject(fn {_, v} -> v in [nil, ""] end) |> URI.encode_query()
    if query == "", do: base, else: base <> "?" <> query
  end

  defp page_path(kind, params, page),
    do: list_path(kind, Map.put(params, "page", Integer.to_string(page)))

  defp title(:donors), do: "Biggest donors"
  defp title(:committees), do: "Committees that received the most"
  defp title(:cities), do: "Cities, by total given"
  defp title(:employers), do: "Employers, by total given"
  defp title(:parties), do: "Candidates by party"

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} nav={nav_for_kind(@kind)} full_width>
      <main style="padding:28px 40px 56px;max-width:980px" id={"browse-#{@kind}"}>
        <h1 style="margin:0 0 6px;font-size:30px;font-weight:800;color:var(--ca-navy)">
          {title(@kind)}
        </h1>
        <p style="color:var(--ca-muted)">
          Itemized gifts we loaded, 2023-2024. Clean gifts only; flagged Form 496 gifts are in no total.
          Money passed between committees can be counted more than once.
          <span :if={@kind == :donors}>
            Donors are grouped by exact name, city and employer as written, so one donor may appear more than once under different spellings.
          </span>
        </p>

        <div :if={@error} class="text-sm" id="browse-error">{@error}</div>

        <%= if @result do %>
          <div
            :if={@kind in [:donors, :committees, :cities, :employers]}
            class="flex gap-2 text-sm"
            id="browse-sort"
          >
            Sort by
            <.link
              patch={list_path(@kind, Map.merge(@params, %{"sort" => "amount", "page" => "1"}))}
              class={["link", @sort == "amount" && "font-semibold"]}
            >amount</.link>
            <.link
              patch={list_path(@kind, Map.merge(@params, %{"sort" => "name", "page" => "1"}))}
              class={["link", @sort == "name" && "font-semibold"]}
            >name</.link>
          </div>

          <div
            :if={@kind == :donors and (@params["city"] || @params["employer"])}
            class="text-sm"
            id="browse-filter"
          >
            Showing donors <span :if={@params["city"]}>from <strong>{@params["city"]}</strong></span>
            <span :if={@params["employer"]}>employed by <strong>{@params["employer"]}</strong></span>
            · <.link patch={~p"/donors"} class="link">clear</.link>
          </div>

          <div class="overflow-x-auto">
            <table class="table table-sm table-stack" id="browse-table">
              <thead>
                <tr><.headers kind={@kind} party={assigns[:party]} /></tr>
              </thead>
              <tbody>
                <tr :for={
                  {row, i} <-
                    Enum.with_index(@result.rows, (@result.page - 1) * Explore.page_size() + 1)
                }>
                  <.row kind={@kind} row={row} i={i} party={assigns[:party]} />
                </tr>
              </tbody>
            </table>
          </div>

          <div
            :if={@kind == :employers and @result[:placeholders] != [] and @result[:placeholders]}
            class="space-y-2"
            id="browse-placeholders"
          >
            <h2 class="font-semibold">Not a real employer</h2>
            <p class="text-sm opacity-70">
              Blank, None, N/A, Retired and similar entries, listed separately.
            </p>
            <table class="table table-sm">
              <tbody>
                <tr :for={r <- @result.placeholders}>
                  <td>
                    <.link navigate={~p"/donors?employer=#{r.employer}"} class="link">{r.employer}</.link>
                  </td>
                  <td class="text-right">{money(r.total)}</td>
                  <td class="text-right">{r.gifts} gifts</td>
                </tr>
              </tbody>
            </table>
          </div>

          <div :if={@result.rows == []} class="text-sm opacity-70" id="browse-empty">
            Nothing to list.
          </div>

          <div class="flex gap-4 text-sm" id="browse-paging">
            <.link
              :if={@result.page > 1}
              patch={page_path(@kind, @params, @result.page - 1)}
              class="link"
            >Previous</.link>
            <span>Page {@result.page}</span>
            <.link
              :if={@result.more?}
              patch={page_path(@kind, @params, @result.page + 1)}
              class="link"
            >Next</.link>
          </div>
        <% end %>
      </main>
    </Layouts.app>
    """
  end

  defp nav_for_kind(:donors), do: :donors
  defp nav_for_kind(:committees), do: :committees
  defp nav_for_kind(_), do: nil

  defp headers(%{kind: :donors} = assigns) do
    ~H"""
    <th>#</th><th>Donor</th><th>City</th><th>Employer</th><th class="text-right">Total</th><th class="text-right">
      Gifts
    </th>
    """
  end

  defp headers(%{kind: :committees} = assigns) do
    ~H"""
    <th>#</th><th>Committee</th><th class="text-right">Received</th><th class="text-right">Gifts</th><th class="text-right">
      Donors
    </th>
    """
  end

  defp headers(%{kind: :cities} = assigns) do
    ~H"""
    <th>#</th><th>City</th><th>State</th><th class="text-right">Total</th><th class="text-right">
      Donors
    </th>
    """
  end

  defp headers(%{kind: :employers} = assigns) do
    ~H"""
    <th>#</th><th>Employer</th><th class="text-right">Total</th><th class="text-right">Donors</th>
    """
  end

  defp headers(%{kind: :parties, party: nil} = assigns) do
    ~H"""
    <th>Party</th><th class="text-right">Candidates</th>
    """
  end

  defp headers(%{kind: :parties} = assigns) do
    ~H"""
    <th>Candidate</th><th>Office</th><th>District</th>
    """
  end

  defp row(%{kind: :donors} = assigns) do
    ~H"""
    <td data-label="#">{@i}</td>
    <td data-label="Donor">
      <.link navigate={~p"/donors/#{@row.id}"} class="link">{@row.name}</.link>
    </td>
    <td data-label="City">
      <.link :if={@row.city} navigate={~p"/donors?city=#{@row.city}"} class="link">{@row.city}</.link>
    </td>
    <td data-label="Employer">
      <.link :if={@row.employer} navigate={~p"/donors?employer=#{@row.employer}"} class="link">{@row.employer}</.link>
    </td>
    <td data-label="Total" class="text-right">{money(@row.total)}</td>
    <td data-label="Gifts" class="text-right">{@row.gifts}</td>
    """
  end

  defp row(%{kind: :committees} = assigns) do
    ~H"""
    <td data-label="#">{@i}</td>
    <td data-label="Committee">
      <.link navigate={~p"/committees/#{@row.filer_id}"} class="link">{@row.name}</.link>
    </td>
    <td data-label="Received" class="text-right">{money(@row.total)}</td>
    <td data-label="Gifts" class="text-right">{@row.gifts}</td>
    <td data-label="Donors" class="text-right">{@row.donors}</td>
    """
  end

  defp row(%{kind: :cities} = assigns) do
    ~H"""
    <td data-label="#">{@i}</td>
    <td data-label="City">
      <.link navigate={~p"/donors?city=#{@row.city}"} class="link">{@row.city}</.link>
    </td>
    <td data-label="State">{@row.state}</td>
    <td data-label="Total" class="text-right">{money(@row.total)}</td>
    <td data-label="Donors" class="text-right">{@row.donors}</td>
    """
  end

  defp row(%{kind: :employers} = assigns) do
    ~H"""
    <td data-label="#">{@i}</td>
    <td data-label="Employer">
      <.link navigate={~p"/donors?employer=#{@row.employer}"} class="link">{@row.employer}</.link>
    </td>
    <td data-label="Total" class="text-right">{money(@row.total)}</td>
    <td data-label="Donors" class="text-right">{@row.donors}</td>
    """
  end

  defp row(%{kind: :parties, party: nil} = assigns) do
    ~H"""
    <td data-label="Party">
      <.link patch={~p"/parties?party=#{@row.party}"} class="link">{@row.party}</.link>
    </td>
    <td data-label="Candidates" class="text-right">{@row.candidates}</td>
    """
  end

  defp row(%{kind: :parties} = assigns) do
    ~H"""
    <td data-label="Candidate">
      <.link navigate={~p"/candidates/#{@row.filer_id}"} class="link">{@row.name}</.link>
    </td>
    <td data-label="Office">{@row.office}</td>
    <td data-label="District">{@row.district}</td>
    """
  end
end
