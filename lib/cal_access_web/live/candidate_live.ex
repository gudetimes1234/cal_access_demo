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
      <main style="padding:28px 40px 56px;max-width:980px" id="candidate-page">
        <div :if={@result == {:error, :not_found}} style="color:var(--ca-muted)">
          No candidate found for filer {@filer_id}
        </div>

        <div :if={@result == {:error, :failed}} class="ca-notice" id="candidate-error">
          This page did not load. Reload to try again.
          <.link navigate={~p"/candidates"}>Back to candidate search</.link>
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
    <p class="ca-breadcrumb">
      <.link navigate={~p"/"}>Home</.link>
      / <.link navigate={~p"/candidates"}>Candidates</.link>
      / {@c.name}
    </p>

    <h1 id="candidate-name" style="margin:0 0 6px;font-size:30px;font-weight:800;color:var(--ca-navy)">
      {@c.name}
    </h1>
    <p id="candidate-attrs" style="margin:0 0 4px">{candidate_attrs_line(@c)}</p>
    <p :if={@c.other_names != []} id="candidate-other-names" style="margin:0 0 4px">
      Also on file as: {Enum.join(@c.other_names, ", ")}
    </p>
    <p style="margin:0 0 20px;color:var(--ca-muted)">not yet checked against official filings</p>

    <div
      :if={@c.same_name != []}
      class="ca-notice"
      id="candidate-same-name"
      style="margin-bottom:24px"
    >
      {CalAccessWeb.Format.plural(length(@c.same_name), "other candidate")} on file as {@c.name}.
      They may be different people; we never merge them.
      <ul style="margin:8px 0 0;padding-left:20px">
        <li :for={s <- @c.same_name}>
          <.link navigate={~p"/candidates/#{s.filer_id}"}>{same_name_label(s)}</.link>
        </li>
      </ul>
    </div>

    <section id="candidate-committees" style="margin-bottom:28px">
      <h2 style="margin:0 0 6px;font-size:26px;font-weight:800;color:var(--ca-navy)">
        Committees this candidate controls
      </h2>

      <div :if={@c.committees == []} style="color:var(--ca-muted)">
        No committee link found for this candidate
      </div>

      <div :if={@c.committees != []} class="ca-table-wrap">
        <table class="ca-data-table">
          <thead>
            <tr>
              <th>Committee</th>
              <th>Status</th>
              <th class="ca-amount">Received</th>
              <th class="ca-amount">Spent</th>
              <th class="ca-amount">Cash on hand</th>
            </tr>
          </thead>
          <tbody>
            <tr :for={com <- @c.committees}>
              <td><.link navigate={~p"/committees/#{com.filer_id}"}>{com.name}</.link></td>
              <td>
                {if com.active, do: "active", else: "terminated"}
                <span :if={com.session_id}>— session {com.session_id}</span>
              </td>
              <td class="ca-amount">{money(com.gift_total)}</td>
              <td class="ca-amount">{money(com.spent)}</td>
              <td class="ca-amount">
                <%= if com.cash do %>
                  {money(com.cash.amount)}
                  <div style="color:var(--ca-muted)">{short_date(com.cash.rpt_date)}</div>
                <% else %>
                  —
                <% end %>
              </td>
            </tr>
          </tbody>
        </table>
      </div>

      <p :if={@c.committees != []} style="margin-top:10px;color:var(--ca-muted)">
        Received = itemized gifts we loaded, 2023-2024. Spent = itemized Schedule E payments.
        Cash = the committee's own latest Form 460 line 16. Committees are never added together:
        they can pass money to each other.
      </p>
    </section>

    <section id="candidate-filings">
      <h2 style="margin:0 0 6px;font-size:26px;font-weight:800;color:var(--ca-navy)">
        Filings since 2015
      </h2>
      <.filing_list rows={@filing_history.rows} paging={@filing_history} />
    </section>
    """
  end

  @missing ["not reported", "N/A"]

  defp candidate_attrs_line(c) do
    parts =
      [
        c.office not in @missing && "Candidate for #{c.office}",
        c.district not in @missing && "District #{c.district}",
        c.party not in @missing && c.party
      ]
      |> Enum.filter(& &1)

    main =
      case parts do
        [] -> "Office, district and party not reported on the state's registration."
        _ -> Enum.join(parts, " · ")
      end

    main <> " · Filer ID #{c.filer_id}"
  end

  defp same_name_label(%{name: name, office: office, district: district}) do
    parts =
      [
        office not in @missing && office,
        district not in @missing && "District #{district}"
      ]
      |> Enum.filter(& &1)

    case parts do
      [] -> name
      _ -> "#{name} — #{Enum.join(parts, ", ")}"
    end
  end
end
