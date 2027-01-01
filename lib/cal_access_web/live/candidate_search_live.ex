defmodule CalAccessWeb.CandidateSearchLive do
  use CalAccessWeb, :live_view

  alias CalAccess.Candidates

  @min_query_length 3

  @impl true
  def mount(_params, _session, socket) do
    {:ok, socket |> assign(:query, "") |> assign(:result, nil)}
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
    <Layouts.app flash={@flash}>
      <div class="max-w-2xl mx-auto py-8 space-y-6">
        <h1 class="text-2xl font-semibold">Candidate search</h1>
        <div class="text-sm opacity-70">not yet checked against official filings</div>

        <form phx-change="search" phx-submit="search" id="candidate-search-form">
          <input
            type="search"
            name="q"
            id="candidate-search-input"
            value={@query}
            placeholder="Search candidate name (e.g. castillo)"
            autocomplete="off"
            phx-debounce="300"
            class="input input-bordered w-full"
          />
        </form>

        <div :if={@result == {:error, :too_short}} class="text-sm opacity-70">
          Type at least 3 characters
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
      </div>
    </Layouts.app>
    """
  end
end
