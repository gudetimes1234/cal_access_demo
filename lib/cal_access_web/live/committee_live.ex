defmodule CalAccessWeb.CommitteeLive do
  use CalAccessWeb, :live_view

  alias CalAccess.Filers
  alias CalAccess.FilingHistory
  alias CalAccess.MoneyOut
  alias Phoenix.LiveView.JS
  import CalAccessWeb.FilingHistoryComponents

  # One view per tab (prompt 23/24): each gets its own address
  # (/committees/:filer_id or /committees/:filer_id/:view), and the tab
  # nav below is built from this same list, so it can't drift from the
  # routes. The "Money received" table's own sort/filter/page state lives
  # in its route's query params instead (`:sort`, `:dir`, `:type`,
  # `:page` -- see `handle_params/3`), so a link to that URL reproduces
  # the exact same view.
  @views [
    {:overview, "Overview", nil},
    {:received, "Money received", "received"},
    {:given, "Money given", "given"},
    {:spending, "Spending", "spending"},
    {:late, "Late filings", "late"},
    {:filings, "All filings", "filings"}
  ]

  @impl true
  def mount(%{"filer_id" => filer_id} = params, _session, socket) do
    view = view_from_param(Map.get(params, "view"))

    {:ok,
     socket
     |> assign(:filer_id, filer_id)
     |> assign(:view, view)
     |> assign(:noindex, true)
     |> load_filing_history(1)
     |> load_money_out(1, 1, 1)}
  end

  defp view_from_param(nil), do: :overview

  defp view_from_param(slug) do
    case Enum.find(@views, fn {_key, _label, path} -> path == slug end) do
      {key, _, _} -> key
      nil -> :overview
    end
  end

  # `sort`/`dir`/`type`/`page` only apply to the `:received` view's "Money
  # received" table -- every other tab keeps the defaults (which just
  # means "unfiltered, biggest gift first" for the totals they show).
  # `handle_params/3` runs after `mount/3` with these same params, and
  # again on every `<.link patch={...}>` click below, so the URL is
  # always the single source of truth for this table's state.
  @impl true
  def handle_params(params, _uri, socket) do
    {gift_sort, gift_dir, gift_type_filter, gift_page} =
      if socket.assigns.view == :received do
        {
          Filers.parse_sort(Map.get(params, "sort", "amount")),
          Filers.parse_dir(Map.get(params, "dir", "desc")),
          Filers.parse_type_filter(Map.get(params, "type", "all")),
          parse_page(Map.get(params, "page", "1"))
        }
      else
        {:amount, :desc, :all, 1}
      end

    filings_page = socket.assigns[:result] |> filings_page()

    {:noreply,
     socket
     |> assign(:gift_sort, gift_sort)
     |> assign(:gift_dir, gift_dir)
     |> assign(:gift_type_filter, gift_type_filter)
     |> load(gift_page, filings_page, gift_sort, gift_dir, gift_type_filter)}
  end

  defp parse_page(p) when is_binary(p) do
    case Integer.parse(p) do
      {n, _} when n > 0 -> n
      _ -> 1
    end
  end

  defp parse_page(_), do: 1

  @impl true
  def handle_event("filings_page", %{"page" => page}, socket) do
    {:noreply,
     load(
       socket,
       socket.assigns.result |> gifts_page(),
       String.to_integer(page),
       socket.assigns.gift_sort,
       socket.assigns.gift_dir,
       socket.assigns.gift_type_filter
     )}
  end

  # "Filing history" section (docs/sections/30_filing_history): every
  # filing this committee has submitted, separate from the gift-filings
  # block above, which only covers Schedule A/C SMRY totals.
  def handle_event("filing_history_page", %{"page" => page}, socket) do
    {:noreply, load_filing_history(socket, String.to_integer(page))}
  end

  def handle_event("spending_page", %{"page" => page}, socket) do
    {:noreply,
     load_money_out(
       socket,
       String.to_integer(page),
       socket.assigns.contributions_made.page,
       socket.assigns.cash_on_hand.page
     )}
  end

  def handle_event("contributions_made_page", %{"page" => page}, socket) do
    {:noreply,
     load_money_out(
       socket,
       socket.assigns.spending.page,
       String.to_integer(page),
       socket.assigns.cash_on_hand.page
     )}
  end

  def handle_event("cash_on_hand_page", %{"page" => page}, socket) do
    {:noreply,
     load_money_out(
       socket,
       socket.assigns.spending.page,
       socket.assigns.contributions_made.page,
       String.to_integer(page)
     )}
  end

  defp load_filing_history(socket, page) do
    assign(socket, :filing_history, FilingHistory.for_filer(socket.assigns.filer_id, page))
  end

  defp gifts_page({:ok, c}), do: c.gifts.page
  defp gifts_page(_), do: 1
  defp filings_page({:ok, c}), do: c.filings.page
  defp filings_page(_), do: 1

  defp load(socket, gifts_page, filings_page, sort, dir, type_filter) do
    result =
      try do
        Filers.committee(socket.assigns.filer_id,
          gifts_page: gifts_page,
          filings_page: filings_page,
          sort: sort,
          dir: dir,
          type_filter: type_filter
        )
      rescue
        e ->
          require Logger

          Logger.error(
            "committee page failed for #{socket.assigns.filer_id}: #{Exception.message(e)}"
          )

          {:error, :failed}
      end

    controlling_candidate =
      try do
        CalAccess.Candidates.controlling_candidate(socket.assigns.filer_id)
      rescue
        _ -> nil
      end

    socket |> assign(:result, result) |> assign(:controlling_candidate, controlling_candidate)
  end

  # Money out: spending, contributions made, cash on hand. Loaded
  # independently of Filers.committee/2 above -- see CalAccess.MoneyOut's
  # moduledoc for why it never joins against `filings`.
  defp load_money_out(socket, spending_page, contributions_made_page, cash_on_hand_page) do
    filer_id = socket.assigns.filer_id

    try do
      socket
      |> assign(:spending, MoneyOut.spending(filer_id, spending_page))
      |> assign(
        :contributions_made,
        MoneyOut.contributions_made(filer_id, contributions_made_page)
      )
      |> assign(:cash_on_hand, MoneyOut.cash_on_hand(filer_id, cash_on_hand_page))
      |> assign(:schedule_d_totals, MoneyOut.schedule_d_totals(filer_id))
      |> assign(:measures, CalAccess.BallotMeasures.for_filer(filer_id))
    rescue
      e ->
        require Logger
        Logger.error("money out failed for #{filer_id}: #{Exception.message(e)}")

        socket
        |> assign(:spending, nil)
        |> assign(:contributions_made, nil)
        |> assign(:cash_on_hand, nil)
        |> assign(:schedule_d_totals, [])
        |> assign(:measures, [])
    end
  end

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} nav={:committees} full_width>
      <div id="committee-page">
        <div :if={@result == {:error, :not_found}} style="padding:28px 40px">
          No committee found for filer {@filer_id}
        </div>

        <div
          :if={@result == {:error, :failed}}
          class="alert alert-warning text-sm"
          id="committee-error"
          style="margin:28px 40px"
        >
          This page did not load. Reload to try again.
          <.link navigate={~p"/"}>Back to donor search</.link>
        </div>

        <div :if={match?({:ok, _}, @result)}>
          {render_committee(assigns)}
        </div>
      </div>
    </Layouts.app>
    """
  end

  defp render_committee(assigns) do
    {:ok, c} = assigns.result
    assigns = assign(assigns, :c, c) |> assign(:views, @views)

    ~H"""
    <main style="padding:28px 40px 56px">
      <p class="ca-breadcrumb">
        <.link navigate={~p"/"}>Home</.link>
        / <.link navigate={~p"/committees"}>Committees</.link>
        / {@c.name}
      </p>

      <div class="ca-page-head">
        <div style="flex:1 1 440px">
          <h1 id="committee-name">{@c.name}</h1>
          <p class="ca-page-subtitle">
            <span :if={@controlling_candidate} id="committee-controlling-candidate">
              Campaign committee, controlled by <.link navigate={
                ~p"/candidates/#{@controlling_candidate.filer_id}"
              }>{@controlling_candidate.name}</.link>.
            </span>
            <br />State filer ID {@c.filer_id}
          </p>
        </div>
        <div style="flex:0 0 auto">
          <p style="margin:0 0 8px;font-weight:700">Election cycle</p>
          <div class="ca-pills">
            <button type="button" aria-pressed="true">2023 to 2024</button>
          </div>
        </div>
      </div>

      <dl class="ca-page-stats">
        <div>
          <dt>Itemized gifts received</dt><dd>{money(@c.gifts.clean_total)}</dd>
        </div>
        <div>
          <dt>Itemized spending</dt><dd>{spending_total(@spending)}</dd>
        </div>
        <div>
          <dt>Cash on hand, latest filing</dt>
          <dd>
            {latest_cash(@cash_on_hand)}
            <div :if={cash_as_of(@cash_on_hand)} style="color:var(--ca-muted);font-weight:400">
              {cash_as_of(@cash_on_hand)}
            </div>
          </dd>
        </div>
      </dl>

      <div
        :if={@measures != []}
        style="border:1px solid var(--ca-border-strong);border-radius:4px;padding:16px;margin-bottom:24px;font-size:15px"
        id="committee-measures"
      >
        <div style="font-weight:700;margin-bottom:6px">
          Ballot measures this committee named on its cover pages
        </div>
        <ul style="margin:0;padding-left:20px">
          <li :for={m <- @measures}>
            <.link :if={m.key} navigate={~p"/measures/#{m.key}"} style="font-weight:600">{m.label}</.link>
            <span :if={m.key && m.official_title}>{m.official_title}</span>
            <span :if={m.key}> — </span>
            <span :if={m.source != "committee name"}>
              <span :if={m.number && !m.key}>No. {m.number} · </span>"{m.name || "(no name given)"}"<span :if={
                m.place
              }> · {m.place}</span>
              <span :if={m.election}> · election {m.election}</span>
            </span>
            <span :if={m.source == "committee name"} style="color:var(--ca-muted)">(from this committee's own name)</span>
            — {m.stance}
          </li>
        </ul>
        <div style="color:var(--ca-muted);margin-top:6px">
          As written by the committee. <.link navigate={~p"/measures"}>All measures</.link>
        </div>
      </div>

      <nav class="ca-views" aria-label="Views of this committee">
        <a
          :for={{key, label, path} <- @views}
          href={
            if path, do: ~p"/committees/#{@c.filer_id}/#{path}", else: ~p"/committees/#{@c.filer_id}"
          }
          class={key == @view and "ca-on"}
          aria-current={key == @view && "page"}
        >
          {label}
        </a>
      </nav>

      <%= case @view do %>
        <% :overview -> %>
          {render_overview(assigns)}
        <% :received -> %>
          {render_received(assigns)}
        <% :given -> %>
          {render_given(assigns)}
        <% :spending -> %>
          {render_spending_view(assigns)}
        <% :late -> %>
          {render_late(assigns)}
        <% :filings -> %>
          {render_filings_view(assigns)}
      <% end %>
    </main>
    """
  end

  defp render_overview(assigns) do
    ~H"""
    <section style="padding-top:20px">
      <h2 style="margin:0 0 6px;font-size:26px;font-weight:800;color:var(--ca-navy)">Overview</h2>
      <p style="margin:0 0 20px;max-width:720px">
        What this committee reported and what we loaded from its public filings, 2023 to 2024.
        Pick a tab above for the detail behind any of these numbers.
      </p>
      <ul style="line-height:2">
        <li>
          <.link navigate={~p"/committees/#{@c.filer_id}/received"}>Money received</.link>
          — {@c.gifts.total_clean_count} gifts, {money(@c.gifts.clean_total)}
        </li>
        <li>
          <.link navigate={~p"/committees/#{@c.filer_id}/given"}>Money given</.link>
          — {given_summary(@contributions_made)}
        </li>
        <li>
          <.link navigate={~p"/committees/#{@c.filer_id}/spending"}>Spending</.link>
          — {spending_summary(@spending)}
        </li>
        <li><.link navigate={~p"/committees/#{@c.filer_id}/late"}>Late filings</.link></li>
        <li>
          <.link navigate={~p"/committees/#{@c.filer_id}/filings"}>All filings</.link>
          — {@c.filings.total_count} filings, {@filing_history.total_count} in filing history
        </li>
      </ul>
    </section>
    """
  end

  defp given_summary(nil), do: "not loaded"
  defp given_summary(c), do: "#{c.total_count} payments, #{money(c.sum)}"
  defp spending_summary(nil), do: "not loaded"
  defp spending_summary(s), do: "#{s.total_count} payments, #{money(s.sum)}"
  defp spending_total(nil), do: "not loaded"
  defp spending_total(s), do: money(s.sum)
  defp latest_cash(nil), do: "not reported"
  defp latest_cash(%{rows: [latest | _]}), do: money(latest.ending_cash)
  defp latest_cash(_), do: "not reported"

  # "as of" the end of the reporting period the balance belongs to; falls
  # back to when the filing itself was filed only when `thru_date` is
  # missing. Same rule as the candidate page (docs/rules.md "Candidate
  # committee status and races").
  defp cash_as_of(%{rows: [%{thru_date: thru_date} | _]}) when not is_nil(thru_date),
    do: "as of #{short_date(thru_date)}"

  defp cash_as_of(%{rows: [%{rpt_date: rpt_date} | _]}) when not is_nil(rpt_date),
    do: "filed #{short_date(rpt_date)}"

  defp cash_as_of(_), do: nil

  # The 3 type-filter pills. "Loans" never appears: this dataset has zero
  # loan rows (Schedule B loans aren't loaded by this pipeline at all),
  # and a filter with nothing behind it is never shown (docs/rules.md
  # "never a button for something that isn't built").
  @type_filters [{:all, "All"}, {:money, "Money"}, {:goods, "Goods and services"}]

  # Sortable columns. `label` is what the header link shows; `default_dir`
  # is the direction a first click on that column uses (desc for
  # amount/date-like columns, asc for text columns), matching the table
  # headers in order.
  @gift_sort_columns [
    {:contributor, "Contributor", :asc},
    {:type, "Type", :asc},
    {:city, "City, state", :asc},
    {:employer, "Employer, occupation", :asc},
    {:amount, "Amount", :desc},
    {:date, "Gift date", :desc},
    {:filed, "Filed date", :desc},
    {:tran, "Transaction #", :asc},
    {:cmte_id, "Contributor ID", :asc}
  ]

  defp render_received(assigns) do
    assigns =
      assigns
      |> assign(:type_filters, @type_filters)
      |> assign(:gift_sort_columns, @gift_sort_columns)

    ~H"""
    <section style="padding-top:20px" id="committee-gifts">
      <h2 style="margin:0 0 6px;font-size:26px;font-weight:800;color:var(--ca-navy)">
        Money received
      </h2>
      <p style="margin:0 0 20px;max-width:720px">
        Every gift this committee listed by name, 2023 to 2024, from the state's own filings.
        Select a contributor to see who else they gave to.
      </p>

      <div
        id="committee-gift-filters"
        class="ca-pills"
        style="margin-bottom:12px"
        aria-label="Filter by gift type"
      >
        <.link
          :for={{key, label} <- @type_filters}
          :if={Map.get(@c.gifts.type_counts, key, 0) > 0}
          patch={gift_view_url(@c.filer_id, @c.gifts.sort, @c.gifts.dir, key, 1)}
          aria-pressed={key == @c.gifts.type_filter && "true"}
          aria-current={key == @c.gifts.type_filter && "true"}
          class={key == @c.gifts.type_filter && "ca-on"}
        >
          {label} ({Map.get(@c.gifts.type_counts, key, 0)})
        </.link>
      </div>

      <div :if={@c.gifts.filtered_count > 0} style="font-weight:700;margin-bottom:12px">
        Sum: {money(@c.gifts.filtered_total)} ({@c.gifts.filtered_count} gifts) — our itemized sum, not the
        committee's reported total (see "All filings" for that)
      </div>
      <div
        :if={@c.gifts.filtered_count == 0 and @c.gifts.type_filter != :all}
        style="color:var(--ca-muted)"
      >
        No gifts match this filter
      </div>
      <div
        :if={@c.gifts.filtered_count == 0 and @c.gifts.type_filter == :all and @c.gifts.flagged == []}
        style="color:var(--ca-muted)"
      >
        No gifts loaded for 2023-2024
      </div>

      <div style="margin-bottom:12px">
        <.link
          id="committee-gifts-csv"
          href={
            ~p"/committees/#{@c.filer_id}/received.csv?sort=#{@c.gifts.sort}&dir=#{@c.gifts.dir}&type=#{@c.gifts.type_filter}"
          }
          download
        >
          Download these results (CSV)
        </.link>
      </div>

      <div class="ca-table-wrap">
        <table class="ca-data-table ca-gift-table" id="committee-gift-list">
          <thead>
            <tr>
              <th
                :for={{col, label, default_dir} <- @gift_sort_columns}
                class={col in [:type, :city, :employer, :tran, :cmte_id] && "ca-extra-cols"}
                style={col == :contributor && "width:26%"}
              >
                <.link patch={
                  gift_sort_url(
                    @c.filer_id,
                    @c.gifts.sort,
                    @c.gifts.dir,
                    @c.gifts.type_filter,
                    col,
                    default_dir
                  )
                }>
                  {label}<span :if={@c.gifts.sort == col}>{if @c.gifts.dir == :asc,
                    do: " ▲",
                    else: " ▼"}</span>
                </.link>
              </th>
              <th>Filing</th>
            </tr>
          </thead>
          <tbody>
            <.gift_row
              :for={{g, idx} <- Enum.with_index(@c.gifts.clean)}
              gift={g}
              idx={idx}
              kind="clean"
            />
          </tbody>
        </table>
      </div>

      <div :if={@c.gifts.flagged != []} style="margin-top:16px">
        <div style="font-weight:700;color:var(--ca-muted)">Flagged — not counted above</div>
        <div class="ca-table-wrap" style="margin-top:8px">
          <table class="ca-data-table">
            <tbody>
              <.gift_row
                :for={{g, idx} <- Enum.with_index(@c.gifts.flagged)}
                gift={g}
                idx={idx}
                kind="flagged"
                flagged
              />
            </tbody>
          </table>
        </div>
      </div>

      <div class="ca-table-footer">
        <p style="margin:0;color:var(--ca-muted)">
          Showing {length(@c.gifts.clean)} of {@c.gifts.filtered_count} gifts
        </p>
        <.gift_pager
          filer_id={@c.filer_id}
          sort={@c.gifts.sort}
          dir={@c.gifts.dir}
          type_filter={@c.gifts.type_filter}
          page={@c.gifts.page}
          total_pages={@c.gifts.total_pages}
        />
      </div>
    </section>
    """
  end

  # Amount as the active header's column name, e.g. "Amount" when sorted
  # by amount -- clicking it again flips `dir`; clicking a different
  # column starts that column at its own default direction. Always
  # resets to page 1 (a sort/filter change rarely lines up with the page
  # the reader was on).
  defp gift_sort_url(filer_id, current_sort, current_dir, type_filter, col, default_dir) do
    new_dir =
      if current_sort == col do
        if current_dir == :asc, do: :desc, else: :asc
      else
        default_dir
      end

    gift_view_url(filer_id, col, new_dir, type_filter, 1)
  end

  defp gift_view_url(filer_id, sort, dir, type_filter, page) do
    ~p"/committees/#{filer_id}/received?sort=#{sort}&dir=#{dir}&type=#{type_filter}&page=#{page}"
  end

  # A small patch-based pager just for the "Money received" table, so its
  # page is part of the URL (`<.pager>` in core_components.ex is
  # phx-click-based and shared by 4 other tabs we're not touching here).
  attr :filer_id, :string, required: true
  attr :sort, :atom, required: true
  attr :dir, :atom, required: true
  attr :type_filter, :atom, required: true
  attr :page, :integer, required: true
  attr :total_pages, :integer, required: true

  defp gift_pager(assigns) do
    ~H"""
    <div
      :if={@total_pages > 1}
      class="flex gap-3 items-center text-sm flex-wrap"
      id="committee-gifts-pager"
    >
      <.link
        :if={@page > 1}
        patch={gift_view_url(@filer_id, @sort, @dir, @type_filter, 1)}
        class="link"
      >
        First
      </.link>
      <.link
        :if={@page > 1}
        patch={gift_view_url(@filer_id, @sort, @dir, @type_filter, @page - 1)}
        class="link"
      >
        &lsaquo; Prev
      </.link>
      <span>Page {@page} of {@total_pages}</span>
      <.link
        :if={@page < @total_pages}
        patch={gift_view_url(@filer_id, @sort, @dir, @type_filter, @page + 1)}
        class="link"
      >
        Next &rsaquo;
      </.link>
      <.link
        :if={@page < @total_pages}
        patch={gift_view_url(@filer_id, @sort, @dir, @type_filter, @total_pages)}
        class="link"
      >
        Last
      </.link>
    </div>
    """
  end

  attr :gift, :map, required: true
  attr :flagged, :boolean, default: false
  attr :idx, :integer, required: true
  attr :kind, :string, required: true

  defp gift_row(assigns) do
    assigns = assign(assigns, :details_id, "gift-details-#{assigns.kind}-#{assigns.idx}")

    ~H"""
    <tr>
      <td>
        <.donor_link gift={@gift} />
        <span :if={@flagged} style="color:var(--ca-muted)">({@gift.flag_label})</span>
      </td>
      <td class="ca-extra-cols">{@gift.type_label}</td>
      <td class="ca-extra-cols">{clean_join([@gift.city, @gift.state])}</td>
      <td class="ca-extra-cols">{clean_join([@gift.employer, @gift.occupation])}</td>
      <td class="ca-amount">{money(@gift.amount)}</td>
      <td style="white-space:nowrap">
        {short_date(@gift.rcpt_date)}
        <span
          :if={@gift.date_may_be_typo}
          title="This date falls outside the filing's own reporting period. Shown as filed."
        >*</span>
      </td>
      <td class="ca-wide-cols" style="white-space:nowrap">{short_date(@gift.filed_date)}</td>
      <td class="ca-wide-cols">{@gift.tran_id}</td>
      <td class="ca-wide-cols"><.contributor_id gift={@gift} /></td>
      <td style="white-space:nowrap">
        <.link href={@gift.pdf_url} target="_blank">See PDF</.link>
        <span class="ca-row-details">
          <button
            type="button"
            class="ca-button-secondary"
            aria-expanded="false"
            aria-controls={@details_id}
            phx-click={
              JS.toggle(to: "##{@details_id}")
              |> JS.toggle_attribute({"aria-expanded", "true", "false"})
            }
          >
            Details
          </button>
        </span>
      </td>
    </tr>
    <tr class="ca-row-details" id={@details_id} hidden style="display:none">
      <td colspan="10">
        <dl>
          <dt class="ca-d-extra">Type</dt><dd class="ca-d-extra">{@gift.type_label}</dd>
          <dt class="ca-d-extra">City, state</dt><dd class="ca-d-extra">
            {clean_join([@gift.city, @gift.state])}
          </dd>
          <dt class="ca-d-extra">Employer, occupation</dt><dd class="ca-d-extra">
            {clean_join([@gift.employer, @gift.occupation])}
          </dd>
          <dt class="ca-d-wide">Filed date</dt><dd class="ca-d-wide">
            {short_date(@gift.filed_date)}
          </dd>
          <dt class="ca-d-wide">Transaction #</dt><dd class="ca-d-wide">{@gift.tran_id}</dd>
          <%= if @gift.contributor_cmte_id do %>
            <dt class="ca-d-wide">Contributor ID</dt><dd class="ca-d-wide">
              <.contributor_id gift={@gift} />
            </dd>
          <% end %>
        </dl>
      </td>
    </tr>
    """
  end

  # The committee ID the filer typed for this contributor, as filed. Linked
  # to that committee's page only when the state's own registry (filers, or
  # its old-to-new filer_xrefs table) knows the ID; plain text otherwise;
  # nothing at all when the field was blank. Never guessed from a name.
  attr :gift, :map, required: true

  defp contributor_id(assigns) do
    ~H"""
    <%= cond do %>
      <% @gift.contributor_cmte_id == nil -> %>
      <% @gift.contributor_cmte_filer_id -> %>
        <.link
          navigate={~p"/committees/#{@gift.contributor_cmte_filer_id}"}
          title="As filed; opens the committee the state lists under this ID"
        >
          {@gift.contributor_cmte_id}
        </.link>
      <% true -> %>
        <span title="As filed. Not a filer ID the state lists (often a federal FEC number).">{@gift.contributor_cmte_id}</span>
    <% end %>
    """
  end

  defp render_given(assigns) do
    ~H"""
    <section style="padding-top:20px" id="committee-contributions-made">
      <h2 style="margin:0 0 6px;font-size:26px;font-weight:800;color:var(--ca-navy)">Money given</h2>
      {render_contributions_made(assigns)}
    </section>
    """
  end

  defp render_spending_view(assigns) do
    ~H"""
    <section style="padding-top:20px" id="committee-spending">
      <h2 style="margin:0 0 6px;font-size:26px;font-weight:800;color:var(--ca-navy)">Spending</h2>
      {render_spending(assigns)}
    </section>
    """
  end

  defp render_late(assigns) do
    ~H"""
    <section style="padding-top:20px">
      <.live_component
        module={CalAccessWeb.LateFilingsComponents}
        id="late-filings"
        filer_id={@c.filer_id}
      />
    </section>
    """
  end

  defp render_filings_view(assigns) do
    ~H"""
    <section style="padding-top:20px" id="committee-filings">
      <h2 style="margin:0 0 6px;font-size:26px;font-weight:800;color:var(--ca-navy)">All filings</h2>
      <div
        :for={f <- @c.filings.rows}
        style="border:1px solid var(--ca-border-strong);border-radius:4px;padding:14px;margin-bottom:10px"
      >
        <div style="font-weight:700">
          {f.form_type} — filed {f.rpt_date}
          <span :if={f.from_date && f.thru_date} style="color:var(--ca-muted);font-weight:400">
            (period {f.from_date} to {f.thru_date})
          </span>
          — <.link href={f.pdf_url} target="_blank">PDF</.link>
        </div>
        <div :if={f.smry}>
          <div>
            Schedule A (monetary): itemized {money(f.smry.monetary.itemized)}, unitemized {money(
              f.smry.monetary.unitemized
            )}, total {money(f.smry.monetary.total)}
          </div>
          <div>
            Schedule C (nonmonetary): itemized {money(f.smry.nonmonetary.itemized)}, unitemized {money(
              f.smry.nonmonetary.unitemized
            )}, total {money(f.smry.nonmonetary.total)}
          </div>
          <div style="font-weight:700">
            Total contributions (as reported): {money(f.smry.combined_total)}
          </div>
        </div>
        <div :if={!f.smry} style="color:var(--ca-muted)">No SMRY totals reported for this filing</div>
      </div>
      <.pager page={@c.filings.page} total_pages={@c.filings.total_pages} event="filings_page" />

      <h3 style="margin:28px 0 8px;font-size:20px;font-weight:800;color:var(--ca-navy)">
        Cash on hand
      </h3>
      {render_cash_on_hand(assigns)}

      <div id="committee-filing-history">
        <h3 style="margin:28px 0 8px;font-size:20px;font-weight:800;color:var(--ca-navy)">
          Filing history
        </h3>
        <p style="color:var(--ca-muted)">
          Filings since 2015 ({@filing_history.total_count}); older ones on
          cal-access.sos.ca.gov — not yet checked against official filings.
          <.link navigate={~p"/filings/#{@c.filer_id}"}>Full list</.link>
        </p>
        <.filing_list rows={@filing_history.rows} paging={@filing_history} />
      </div>
    </section>
    """
  end

  # "not yet checked against official filings" labels every number this
  # section computes (docs/sections.md).
  defp render_spending(assigns) do
    ~H"""
    <div :if={@spending}>
      <div :if={@spending.total_count > 0} style="font-weight:700">
        Sum: {money(@spending.sum)} ({@spending.total_count} payments) — itemized payments we
        loaded, 2023-2024, not yet checked against official filings
      </div>

      <div :if={@spending.rows == []} style="color:var(--ca-muted)">
        No spending loaded for 2023-2024
      </div>

      <ul style="margin:12px 0;padding-left:20px" id="committee-spending-list">
        <li :for={p <- @spending.rows}>
          {money(p.amount)} <span :if={p.expn_date}>on {p.expn_date} </span>to {p.payee}
          <span :if={p.city}>({p.city}, {p.state})</span>
          <span :if={p.expn_code_label}>— {p.expn_code_label}</span>
          — <.link href={p.pdf_url} target="_blank">PDF</.link>
        </li>
      </ul>

      <.pager page={@spending.page} total_pages={@spending.total_pages} event="spending_page" />

      <div :if={@spending.agent_rows != []} style="margin-top:16px">
        <div style="font-weight:700;color:var(--ca-muted)">
          Payments by agent (Schedule G) — detail, not added to the sum above (may already be
          part of a Schedule E payment), not yet checked against official filings
        </div>
        <ul style="margin:8px 0;padding-left:20px;color:var(--ca-muted)">
          <li :for={p <- @spending.agent_rows}>
            {money(p.amount)} <span :if={p.expn_date}>on {p.expn_date} </span>to {p.payee} —
            <.link href={p.pdf_url} target="_blank">PDF</.link>
          </li>
        </ul>
      </div>
    </div>
    """
  end

  defp render_contributions_made(assigns) do
    ~H"""
    <div :if={@contributions_made}>
      <div :if={@contributions_made.total_count > 0} style="font-weight:700">
        Sum: {money(@contributions_made.sum)} ({@contributions_made.total_count} payments) —
        Schedule D payments we loaded, 2023-2024, not yet checked against official filings
      </div>

      <div :if={@contributions_made.rows == []} style="color:var(--ca-muted)">
        No contributions made loaded for 2023-2024
      </div>

      <ul style="margin:12px 0;padding-left:20px" id="committee-contributions-made-list">
        <li :for={c <- @contributions_made.rows}>
          {money(c.amount)} <span :if={c.expn_date}>on {c.expn_date} </span>to {c.recipient}
          <span :if={c.support_oppose}>({c.support_oppose})</span>
          <span :if={c.recipient_cmte_id}>
            — <.link navigate={~p"/committees/#{c.recipient_cmte_id}"}>committee page</.link>
          </span>
          — <.link href={c.pdf_url} target="_blank">PDF</.link>
        </li>
      </ul>

      <.pager
        page={@contributions_made.page}
        total_pages={@contributions_made.total_pages}
        event="contributions_made_page"
      />

      <div :if={@schedule_d_totals != []} style="margin-top:16px" id="committee-schedule-d-reported">
        <h3 style="font-size:16px;font-weight:700">Schedule D as reported, per filing</h3>
        <p style="color:var(--ca-muted)">
          The committee's own Summary Page figures (Schedule D lines 1-3) next to the Schedule D
          rows we loaded for the same filing. Shown side by side, never added together; where they
          differ, the filing's own PDF is the reference.
        </p>
        <div
          :for={t <- @schedule_d_totals}
          style="border:1px solid var(--ca-border-strong);border-radius:4px;padding:12px;margin-bottom:8px"
        >
          <div style="font-weight:700">
            Filed {t.rpt_date}
            <span :if={t.from_date && t.thru_date} style="color:var(--ca-muted);font-weight:400">
              (period {t.from_date} to {t.thru_date})
            </span>
            — <.link href={t.pdf_url} target="_blank">PDF</.link>
          </div>
          <div>
            Reported: itemized {money_or_missing(t.reported_itemized)}, unitemized {money_or_missing(
              t.reported_unitemized
            )}, total {money_or_missing(t.reported_total)}
          </div>
          <div>
            We loaded: {money(t.our_itemized)} ({t.our_row_count} rows)
            <span :if={t.matches?}>— matches the reported itemized line</span>
            <span :if={!t.matches?} style="font-weight:700">— differs from the reported itemized line</span>
          </div>
        </div>
      </div>
    </div>
    """
  end

  defp render_cash_on_hand(assigns) do
    ~H"""
    <div :if={@cash_on_hand}>
      <p style="color:var(--ca-muted)">
        Per filing, as the committee itself reported it — never summed across filings, not yet
        checked against official filings. "Total contributions" here is the committee's own
        Summary Page figure and can include loans received, so it can be a few dollars higher
        than the Itemized gifts sum in "Money received," which is Schedule A/C only.
      </p>

      <div :if={@cash_on_hand.rows == []} style="color:var(--ca-muted)">
        No Form 460 summary totals reported in the filings we loaded
      </div>

      <div
        :for={f <- @cash_on_hand.rows}
        style="border:1px solid var(--ca-border-strong);border-radius:4px;padding:12px;margin-bottom:8px"
      >
        <div style="font-weight:700">
          Filed {f.rpt_date}
          <span :if={f.from_date && f.thru_date}>(period {f.from_date} to {f.thru_date})</span>
          — <.link href={f.pdf_url} target="_blank">PDF</.link>
        </div>
        <div>Beginning cash: {money(f.beginning_cash)}</div>
        <div>Cash payments this period: {money(f.cash_payments)}</div>
        <div style="font-weight:700">Ending cash: {money(f.ending_cash)}</div>
        <div>
          Total contributions: {money(f.contributions_this_period)} this period, {money(
            f.contributions_calendar_year
          )} calendar year to date
        </div>
        <div>
          Total expenditures made: {money(f.expenditures_this_period)} this period, {money(
            f.expenditures_calendar_year
          )} calendar year to date
        </div>
      </div>

      <.pager
        page={@cash_on_hand.page}
        total_pages={@cash_on_hand.total_pages}
        event="cash_on_hand_page"
      />
    </div>
    """
  end

  # "Not reported" beats a false $0.00 (docs/rules.md: never show a zero when
  # the truth is "we don't have this").
  defp money_or_missing(nil), do: "not reported"
  defp money_or_missing(d), do: money(d)

  attr :gift, :map, required: true

  defp donor_link(assigns) do
    ~H"""
    <%= if @gift[:donor_group_id] do %>
      <.link navigate={~p"/donors/#{@gift.donor_group_id}"}>{@gift.donor}</.link>
    <% else %>
      {@gift.donor}
    <% end %>
    """
  end
end
