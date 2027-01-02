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

  # Groups the already-ordered office list (Explore.offices/0) into the
  # four visible headings, without re-sorting.
  defp office_groups(offices) do
    statewide = Explore.statewide_offices()

    grouped =
      Enum.group_by(offices, fn o ->
        cond do
          o.office in statewide -> "Statewide"
          o.office in ["STATE SENATE", "ASSEMBLY"] -> "Legislature"
          o.office in ["N/A", "not reported"] -> "Unknown office"
          true -> "Everything else"
        end
      end)

    ["Statewide", "Legislature", "Everything else", "Unknown office"]
    |> Enum.map(&%{label: &1, offices: Map.get(grouped, &1, [])})
    |> Enum.reject(&(&1.offices == []))
  end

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
        <div style="color:var(--ca-muted);margin-bottom:20px">
          not yet checked against official filings
        </div>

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
            class="ca-input"
          />
        </form>

        <div :if={@result == {:error, :too_short}} style="color:var(--ca-muted);margin-top:12px">
          Type at least 3 characters
        </div>

        <div
          :if={@query == "" && is_nil(@browse)}
          class="ca-notice"
          id="candidate-browse-error"
          style="margin-top:20px"
        >
          The office list did not load. Try again.
        </div>

        <div :if={@query == "" && @browse} style="margin-top:20px" id="candidate-browse">
          <p class="ca-breadcrumb" id="candidate-browse-crumbs">
            <.link patch={~p"/candidates"}>All offices</.link>
            <span :if={@browse.office}>
              / <.link patch={~p"/candidates?office=#{@browse.office}"}>{@browse.office}</.link>
            </span>
            <span :if={@browse.district}> / {@browse.district}</span>
          </p>

          <%= cond do %>
            <% @browse[:offices] -> %>
              <h2 style="margin:0 0 10px;font-size:22px;font-weight:800;color:var(--ca-navy)">
                Pick an office
              </h2>
              <div class="ca-table-wrap">
                <table class="ca-data-table" id="candidate-offices">
                  <thead>
                    <tr>
                      <th>Office</th><th class="ca-amount">Candidates</th>
                    </tr>
                  </thead>
                  <tbody>
                    <%= for group <- office_groups(@browse.offices) do %>
                      <tr>
                        <th colspan="2" scope="rowgroup">{group.label}</th>
                      </tr>
                      <tr :for={o <- group.offices}>
                        <td><.link patch={~p"/candidates?office=#{o.office}"}>{o.office}</.link></td>
                        <td class="ca-amount">{o.candidates}</td>
                      </tr>
                    <% end %>
                  </tbody>
                </table>
              </div>
              <p style="margin-top:10px;color:var(--ca-muted)">
                N/A is what the state's own code table prints for that office code; not reported
                means the candidate's registration carried no office code at all. Both are shown
                as filed.
              </p>
            <% @browse[:districts] -> %>
              <h2 style="margin:0 0 10px;font-size:22px;font-weight:800;color:var(--ca-navy)">
                Pick a district
              </h2>
              <div class="ca-table-wrap">
                <table class="ca-data-table" id="candidate-districts">
                  <thead>
                    <tr>
                      <th>District</th><th class="ca-amount">Candidates</th>
                    </tr>
                  </thead>
                  <tbody>
                    <tr :for={d <- @browse.districts}>
                      <td>
                        <.link patch={~p"/candidates?office=#{@browse.office}&district=#{d.district}"}>
                          {d.district}
                        </.link>
                      </td>
                      <td class="ca-amount">{d.candidates}</td>
                    </tr>
                  </tbody>
                </table>
              </div>
            <% true -> %>
              <h2 style="margin:0 0 10px;font-size:22px;font-weight:800;color:var(--ca-navy)">
                Pick a person
              </h2>
              <div class="ca-table-wrap">
                <table class="ca-data-table" id="candidate-people">
                  <thead>
                    <tr>
                      <th>Name</th><th>Party</th>
                    </tr>
                  </thead>
                  <tbody>
                    <tr :for={c <- @browse.people}>
                      <td>
                        <.link navigate={~p"/candidates/#{c.filer_id}"}>{c.name}</.link>
                        <span :if={c.same_name} style="color:var(--ca-muted)">
                          (same name, may be different people)
                        </span>
                      </td>
                      <td>{c.party}</td>
                    </tr>
                  </tbody>
                </table>
              </div>
              <div :if={@browse.people == []} style="color:var(--ca-muted);margin-top:10px">
                No candidates here.
              </div>
          <% end %>
        </div>

        <div :if={match?({:ok, %{rows: []}}, @result)} style="color:var(--ca-muted);margin-top:16px">
          No matches
        </div>

        <div
          :if={match?({:ok, %{rows: [_ | _]}}, @result)}
          class="ca-table-wrap"
          style="margin-top:16px"
        >
          <table class="ca-data-table" id="candidate-results">
            <thead>
              <tr>
                <th>Name</th><th>Office</th><th>District</th><th>Party</th><th>Status</th>
              </tr>
            </thead>
            <tbody>
              <tr :for={c <- elem(@result, 1).rows}>
                <td>
                  <.link navigate={~p"/candidates/#{c.filer_id}"}>{c.display_name}</.link>
                  <span :if={c.same_name} style="color:var(--ca-muted)">
                    (same name, may be different people)
                  </span>
                </td>
                <td>{c.office}</td>
                <td>{c.district}</td>
                <td>{c.party}</td>
                <td>{c.status || "status not reported"}</td>
              </tr>
            </tbody>
          </table>
        </div>

        <div
          :if={match?({:ok, %{truncated: true}}, @result)}
          style="color:var(--ca-muted);margin-top:12px"
        >
          More than 50 matches — showing the 50 largest
        </div>
      </main>
    </Layouts.app>
    """
  end
end
