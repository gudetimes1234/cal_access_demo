defmodule CalAccessWeb.CandidateSearchLive do
  use CalAccessWeb, :live_view

  alias CalAccess.Candidates
  alias CalAccess.Explore

  @min_query_length 3

  @impl true
  def mount(_params, _session, socket) do
    {:ok, socket |> assign(:query, "") |> assign(:result, nil)}
  end

  # Browse by office -> district -> person, driven by the URL so it can be
  # shared and the back button works.
  @impl true
  def handle_params(params, _uri, socket) do
    office = blank(params["office"])
    district = blank(params["district"])

    browse =
      cond do
        office && district ->
          %{office: office, district: district, people: Explore.candidates_in(office, district)}

        office ->
          %{office: office, district: nil, districts: Explore.districts(office)}

        true ->
          %{office: nil, district: nil, offices: Explore.offices()}
      end

    {:noreply, assign(socket, :browse, browse)}
  rescue
    e ->
      require Logger
      Logger.error("candidate browse failed: #{Exception.message(e)}")
      {:noreply, assign(socket, :browse, nil)}
  end

  defp blank(nil), do: nil
  defp blank(s), do: if(String.trim(s) == "", do: nil, else: s)

  @impl true
  def handle_event("search", %{"q" => q}, socket) do
    trimmed = String.trim(q)

    result =
      cond do
        trimmed == "" -> nil
        String.length(trimmed) < @min_query_length -> {:error, :too_short}
        true -> Candidates.search(trimmed)
      end

    {:noreply, socket |> assign(:query, q) |> assign(:result, result)}
  end

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} nav={:candidates} full_width>
      <main style="padding:28px 40px 56px;max-width:860px">
        <h1 style="margin:0 0 6px;font-size:30px;font-weight:800;color:var(--ca-navy)">
          Candidate search
        </h1>
        <div style="color:var(--ca-muted);margin-bottom:20px">not yet checked against official filings</div>

        <form phx-change="search" phx-submit="search" id="candidate-search-form">
          <input
            type="search"
            name="q"
            id="candidate-search-input"
            value={@query}
            placeholder="Search candidate name (e.g. castillo)"
            autocomplete="off"
            phx-hook="SearchOnConnect"
            phx-debounce="300"
            class="input input-bordered w-full"
          />
        </form>

        <div :if={@result == {:error, :too_short}} class="text-sm opacity-70">
          Type at least 3 characters
        </div>

        <div :if={@query == "" && is_nil(@browse)} class="text-sm" id="candidate-browse-error">
          The office list did not load. Try again.
        </div>

        <div :if={@query == "" && @browse} class="space-y-3" id="candidate-browse">
          <div class="text-sm breadcrumbs" id="candidate-browse-crumbs">
            <ul>
              <li><.link patch={~p"/candidates"}>All offices</.link></li>
              <li :if={@browse.office}>
                <.link patch={~p"/candidates?office=#{@browse.office}"}>{@browse.office}</.link>
              </li>
              <li :if={@browse.district}>{@browse.district}</li>
            </ul>
          </div>

          <%= cond do %>
            <% @browse[:offices] -> %>
              <h2 class="font-semibold">Pick an office</h2>
              <ul class="grid sm:grid-cols-2 gap-1 text-sm" id="candidate-offices">
                <li :for={o <- @browse.offices}>
                  <.link patch={~p"/candidates?office=#{o.office}"} class="link">{o.office}</.link>
                  <span class="opacity-70">· {o.candidates}</span>
                </li>
              </ul>
            <% @browse[:districts] -> %>
              <h2 class="font-semibold">Pick a district</h2>
              <ul class="grid sm:grid-cols-3 gap-1 text-sm" id="candidate-districts">
                <li :for={d <- @browse.districts}>
                  <.link
                    patch={~p"/candidates?office=#{@browse.office}&district=#{d.district}"}
                    class="link"
                  >
                    {d.district}
                  </.link>
                  <span class="opacity-70">· {d.candidates}</span>
                </li>
              </ul>
            <% true -> %>
              <h2 class="font-semibold">Pick a person</h2>
              <ul class="space-y-1 text-sm" id="candidate-people">
                <li :for={c <- @browse.people}>
                  <.link navigate={~p"/candidates/#{c.filer_id}"} class="link">{c.name}</.link>
                  <span class="opacity-70">· {c.party}</span>
                </li>
              </ul>
              <div :if={@browse.people == []} class="text-sm opacity-70">No candidates here.</div>
          <% end %>
        </div>

        <div :if={match?({:ok, %{rows: []}}, @result)} class="text-sm opacity-70">
          No matches
        </div>

        <ul :if={match?({:ok, %{rows: [_ | _]}}, @result)} class="space-y-2" id="candidate-results">
          <li :for={c <- elem(@result, 1).rows} class="border rounded p-3 text-sm">
            <.link navigate={~p"/candidates/#{c.filer_id}"} class="link font-medium">
              {c.display_name}
            </.link>
            <span class="opacity-70">({c.status || "status not reported"})</span>
          </li>
        </ul>

        <div :if={match?({:ok, %{truncated: true}}, @result)} class="text-sm opacity-70">
          More than 50 matches — showing the 50 largest
        </div>
      </main>
    </Layouts.app>
    """
  end
end
