defmodule CalAccessWeb.LateFilingsComponents do
  @moduledoc """
  The "Late filings" block for a committee page (`/committees/:filer_id`).
  A `Phoenix.LiveComponent` (see docs/decisions.md #1 for why, over the
  plain function component AGENTS.md otherwise prefers): it needs its own
  paging state and its own `handle_event`, without adding clauses to
  `CommitteeLive` itself -- other builders are editing that same template
  for their own sections at the same time, and the section brief asks for
  exactly one line added there.
  """
  use Phoenix.LiveComponent

  import CalAccessWeb.Format, only: [money: 1]
  import CalAccessWeb.CoreComponents, only: [pager: 1]

  alias CalAccess.LateFilings

  @impl true
  def mount(socket) do
    {:ok,
     socket
     |> assign(:contributions_page, 1)
     |> assign(:ies_page, 1)
     |> assign(:slate_page, 1)}
  end

  @impl true
  def update(%{filer_id: filer_id}, socket) do
    socket = assign(socket, :filer_id, filer_id)
    {:ok, load(socket)}
  end

  @impl true
  def handle_event("contributions_page", %{"page" => page}, socket) do
    {:noreply, socket |> assign(:contributions_page, String.to_integer(page)) |> load()}
  end

  def handle_event("ies_page", %{"page" => page}, socket) do
    {:noreply, socket |> assign(:ies_page, String.to_integer(page)) |> load()}
  end

  def handle_event("slate_page", %{"page" => page}, socket) do
    {:noreply, socket |> assign(:slate_page, String.to_integer(page)) |> load()}
  end

  defp load(socket) do
    filer_id = socket.assigns.filer_id

    contributions =
      LateFilings.committee_contributions(filer_id, socket.assigns.contributions_page)

    ies = LateFilings.committee_independent_expenditures(filer_id, socket.assigns.ies_page)
    slate = LateFilings.committee_slate_mailer_payments(filer_id, socket.assigns.slate_page)

    socket
    |> assign(:contributions, contributions)
    |> assign(:ies, ies)
    |> assign(:slate, slate)
    |> assign(:empty?, contributions.rows == [] and ies.rows == [] and slate.rows == [])
  end

  @impl true
  def render(assigns) do
    ~H"""
    <section id="committee-late-filings" class="space-y-3">
      <h2 class="text-lg font-semibold">Late filings</h2>
      <div class="text-sm opacity-70">
        24-hour / late reports, 2023-2024 cycle -- not yet checked against official filings.
        These amounts overlap by design with the gifts above (a late contribution is typically
        disclosed again on the regular Form 460 once it arrives); never added to either total.
      </div>

      <div :if={@empty?} class="text-sm opacity-70">
        No late filings in the cycle we loaded
      </div>

      <div :if={@contributions.rows != []} class="space-y-2">
        <h3 class="font-medium text-sm">
          Late contributions — reported on Form 497, 2023-2024
        </h3>
        <ul class="list-disc list-inside text-sm space-y-1" id="committee-late-contributions">
          <li :for={c <- @contributions.rows}>
            {money(c.amount)} on {c.ctrib_date}
            {if c.direction == :received, do: "received from", else: "made to"}
            {c.other_naml} — <.link href={c.pdf_url} target="_blank" class="link">PDF</.link>
          </li>
        </ul>
        <.pager
          page={@contributions.page}
          total_pages={@contributions.total_pages}
          event="contributions_page"
          target={@myself}
        />
      </div>

      <div :if={@ies.rows != []} class="space-y-2">
        <h3 class="font-medium text-sm">Late independent expenditures (Form 496)</h3>
        <ul class="list-disc list-inside text-sm space-y-1" id="committee-late-ies">
          <li :for={e <- @ies.rows}>
            {money(e.amount)} on {e.exp_date}
            <span :if={e.sup_opp_cd == "S"}>supporting</span>
            <span :if={e.sup_opp_cd == "O"}>opposing</span>
            {e.cand_naml || e.bal_name} —
            <.link href={e.pdf_url} target="_blank" class="link">PDF</.link>
          </li>
        </ul>
        <.pager page={@ies.page} total_pages={@ies.total_pages} event="ies_page" target={@myself} />
      </div>

      <div :if={@slate.rows != []} class="space-y-2">
        <h3 class="font-medium text-sm">Slate mailer late payments (Form 498)</h3>
        <ul class="list-disc list-inside text-sm space-y-1" id="committee-late-slate">
          <li :for={s <- @slate.rows}>
            <%= if s.kind == "payment" do %>
              {money(s.amount)} payment received from {s.payor_naml}
            <% else %>
              {money(s.amount)} attributed to <span :if={s.sup_opp_cd == "S"}>supporting</span>
              <span :if={s.sup_opp_cd == "O"}>opposing</span>
              {s.cand_naml || s.bal_name}
            <% end %>
            — <.link href={s.pdf_url} target="_blank" class="link">PDF</.link>
          </li>
        </ul>
        <.pager
          page={@slate.page}
          total_pages={@slate.total_pages}
          event="slate_page"
          target={@myself}
        />
      </div>
    </section>
    """
  end
end
