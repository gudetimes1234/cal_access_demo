defmodule CalAccessWeb.LobbyingLive do
  use CalAccessWeb, :live_view

  alias CalAccess.Lobbying
  import CalAccessWeb.Format, only: [money: 1, plural: 2, shorten: 1, count: 1]

  @impl true
  def mount(_params, _session, socket) do
    {:ok, socket |> assign(:noindex, true) |> assign(:page_title, "Lobbying")}
  end

  @impl true
  def handle_params(params, _uri, socket) do
    {:noreply, load(socket, socket.assigns.live_action, params)}
  end

  defp load(socket, :index, _params) do
    assign(socket,
      summary: Lobbying.summary(),
      firms: Lobbying.filers("firm", limit: 10).rows,
      employers: Lobbying.filers("employer", limit: 10).rows,
      failed: false
    )
  rescue
    e -> fail(socket, e)
  end

  defp load(socket, action, params) when action in [:firms, :employers] do
    kind = if action == :firms, do: "firm", else: "employer"
    page = max(String.to_integer(params["page"] || "1"), 1)

    assign(socket,
      kind: kind,
      list: Lobbying.filers(kind, page: page),
      match_rate: Lobbying.summary().match_rate,
      failed: false
    )
  rescue
    e -> fail(socket, e)
  end

  defp load(socket, action, %{"id" => id}) when action in [:firm, :employer] do
    kind = Atom.to_string(action)

    assign(socket,
      kind: kind,
      filer: Lobbying.filer(kind, id),
      match_rate: Lobbying.summary().match_rate,
      failed: false
    )
  rescue
    e -> fail(socket, e)
  end

  defp fail(socket, e) do
    require Logger
    Logger.error("lobbying failed: #{Exception.message(e)}")

    assign(socket,
      failed: true,
      summary: nil,
      firms: [],
      employers: [],
      list: nil,
      filer: nil,
      kind: nil,
      match_rate: nil
    )
  end

  attr :match_rate, :any, default: nil

  defp mismatch_note(assigns) do
    ~H"""
    <p style="color:var(--ca-muted);font-size:15px;margin:0 0 20px" id="lobbying-mismatch-note">
      Firms and employers often report different amounts for the same payment.
      <span :if={@match_rate}>Across every employer-firm quarter, only {@match_rate}% match to the cent.</span>
    </p>
    """
  end

  @impl true
  def render(%{live_action: :index} = assigns) do
    ~H"""
    <Layouts.app flash={@flash} nav={:lobbying_firms} full_width>
      <main style="padding:28px 40px 56px;max-width:980px" id="lobbying-page">
        <h1 style="margin:0 0 6px;font-size:30px;font-weight:800;color:var(--ca-navy)">
          Lobbying, 2023-2024
        </h1>
        <p style="color:var(--ca-muted);margin:0 0 12px">
          Firms report what they were paid (Form 625). Employers report what they paid (Form 635).
          The same money appears on both sides, so the two are shown next to each other and never added up.
          Not yet checked against official filings.
        </p>
        <.mismatch_note match_rate={@summary && @summary.match_rate} />
        <div :if={@failed} class="alert alert-error text-sm" id="lobbying-error">
          This page did not load. Try again.
        </div>

        <div :if={@summary} class="grid sm:grid-cols-2 gap-4 text-sm" id="lobbying-summary">
          <div class="border rounded p-3">
            <div class="font-medium">Firms said they received</div>
            <div class="text-xl">{money(@summary.firm_total)}</div>
            <div class="opacity-70">
              {plural(@summary.firms, "firm")} · {plural(@summary.firm_filings, "filing")}
            </div>
          </div>
          <div class="border rounded p-3">
            <div class="font-medium">Employers said they paid</div>
            <div class="text-xl">{money(@summary.employer_total)}</div>
            <div class="opacity-70">
              {plural(@summary.employers, "employer")} · {plural(@summary.employer_filings, "filing")}
            </div>
          </div>
          <div class="sm:col-span-2 opacity-70" id="lobbying-match">
            Where both sides name each other, the two statements agree to the cent in {count(
              @summary.agree
            )} of {count(@summary.periods)} employer-firm quarters ({@summary.match_rate}%).
            Most misses are the same payment placed in neighbouring quarters, or a name spelled differently on the two forms.
          </div>
        </div>

        <div class="grid md:grid-cols-2 gap-6">
          <section id="lobbying-top-firms" class="space-y-2">
            <h2 class="text-lg font-semibold">
              Firms paid the most
              <.link navigate={~p"/lobbying/firms"} class="link text-sm font-normal ml-2">see all</.link>
            </h2>
            <ol class="list-decimal list-inside text-sm space-y-1">
              <li :for={f <- @firms}>
                <.link navigate={~p"/lobbying/firms/#{f.filer_id}"} class="link" title={f.name}>{shorten(
                  f.name
                )}</.link>
                · {money(f.total)}
              </li>
            </ol>
          </section>
          <section id="lobbying-top-employers" class="space-y-2">
            <h2 class="text-lg font-semibold">
              Employers that paid the most
              <.link navigate={~p"/lobbying/employers"} class="link text-sm font-normal ml-2">see all</.link>
            </h2>
            <ol class="list-decimal list-inside text-sm space-y-1">
              <li :for={e <- @employers}>
                <.link navigate={~p"/lobbying/employers/#{e.filer_id}"} class="link" title={e.name}>{shorten(
                  e.name
                )}</.link>
                · {money(e.total)}
              </li>
            </ol>
          </section>
        </div>

        <section
          :if={@summary && @summary.excluded != []}
          class="text-sm space-y-1"
          id="lobbying-excluded"
        >
          <h2 class="text-lg font-semibold">Left out, and why</h2>
          <ul class="list-disc list-inside opacity-80">
            <li :for={x <- @summary.excluded}>
              {x.reason}: {plural(x.filings, "filing")}, {plural(x.rows, "row")}, {money(x.total)}
            </li>
          </ul>
          <p class="opacity-70">
            Not loaded: lobbyist registrations (Form 604), lobbying expenses and gifts (Form 635 part 3C, Form 625 part 3),
            and Form 645 payers. The registry tables in the export only cover 1999.
          </p>
        </section>
      </main>
    </Layouts.app>
    """
  end

  def render(%{live_action: action} = assigns) when action in [:firms, :employers] do
    ~H"""
    <Layouts.app flash={@flash} nav={:lobbying_firms} full_width>
      <main style="padding:28px 40px 56px;max-width:980px" id="lobbying-list-page">
        <p class="ca-breadcrumb">
          <.link navigate={~p"/"}>Home</.link> / <.link navigate={~p"/lobbying"}>Lobbying</.link>
        </p>
        <h1 style="margin:0 0 6px;font-size:30px;font-weight:800;color:var(--ca-navy)">
          {if @kind == "firm",
            do: "Lobbying firms, by what they were paid",
            else: "Lobbying employers, by what they paid"}
        </h1>
        <.mismatch_note match_rate={@match_rate} />
        <div :if={@failed} class="alert alert-error text-sm" id="lobbying-error">
          This page did not load. Try again.
        </div>
        <div :if={@list} class="ca-table-wrap">
          <table class="ca-data-table" id="lobbying-list">
            <thead>
              <tr>
                <th>Name</th>
                <th class="ca-amount">
                  {if @kind == "firm", do: "Received (own report)", else: "Paid (own report)"}
                </th>
                <th class="ca-amount">
                  {if @kind == "firm",
                    do: "Employers said they paid",
                    else: "Firms said they received"}
                </th>
                <th class="ca-amount">{if @kind == "firm", do: "Employers", else: "Firms"}</th>
              </tr>
            </thead>
            <tbody>
              <tr :for={f <- @list.rows}>
                <td>
                  <.link navigate={filer_path(@kind, f.filer_id)} title={f.name}>{shorten(f.name)}</.link>
                </td>
                <td class="ca-amount">{money(f.total)}</td>
                <td class="ca-amount">
                  {if f.other_side, do: money(f.other_side), else: "not matched"}
                </td>
                <td class="ca-amount">{f.counterparties}</td>
              </tr>
            </tbody>
          </table>
        </div>
        <div :if={@list} class="flex gap-4 text-sm" id="lobbying-paging">
          <.link :if={@list.page > 1} patch={list_path(@kind, @list.page - 1)} class="link">Previous</.link>
          <span class="opacity-70">Page {@list.page}</span>
          <.link :if={@list.more?} patch={list_path(@kind, @list.page + 1)} class="link">Next</.link>
        </div>
      </main>
    </Layouts.app>
    """
  end

  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} nav={:lobbying_firms} full_width>
      <main style="padding:28px 40px 56px;max-width:980px" id="lobbying-filer-page">
        <p class="ca-breadcrumb">
          <.link navigate={~p"/"}>Home</.link>
          / <.link navigate={~p"/lobbying"}>Lobbying</.link>
          /
          <.link navigate={list_path(@kind, 1)}>{if @kind == "firm", do: "Firms", else: "Employers"}</.link>
        </p>
        <.mismatch_note match_rate={@match_rate} />
        <div :if={@failed} class="alert alert-error text-sm" id="lobbying-error">
          This page did not load. Try again.
        </div>
        <div :if={!@failed && is_nil(@filer)} id="lobbying-not-found">
          <h1 class="text-2xl font-semibold">No {@kind} found</h1>
        </div>

        <%= if @filer do %>
          <div>
            <h1 class="text-2xl font-semibold">{@filer.name}</h1>
            <p class="text-sm opacity-70">
              Lobbying {@kind} · {plural(@filer.filings_n, "filing")} in 2023-2024 · Cal-Access ID {@filer.filer_id}
            </p>
          </div>

          <div class="grid sm:grid-cols-2 gap-4 text-sm" id="lobbying-filer-totals">
            <div class="border rounded p-3">
              <div class="font-medium">
                {if @kind == "firm",
                  do: "Received, by its own reports",
                  else: "Paid, by its own reports"}
              </div>
              <div class="text-xl" id="lobbying-filer-total">{money(@filer.total)}</div>
              <div class="opacity-70">
                {plural(@filer.counterparties, if(@kind == "firm", do: "employer", else: "firm"))}
              </div>
            </div>
            <div class="border rounded p-3">
              <div class="font-medium">
                {if @kind == "firm",
                  do: "Employers said they paid it",
                  else: "Firms said it paid them"}
              </div>
              <div class="text-xl">
                {if @filer.other_side, do: money(@filer.other_side), else: "not matched"}
              </div>
              <div class="opacity-70">
                Only counterparties whose name matched one filer's own cover page.
              </div>
            </div>
          </div>

          <section class="space-y-2" id="lobbying-pairs">
            <h2 class="text-lg font-semibold">
              {if @kind == "firm", do: "Who paid this firm", else: "Which firms this employer paid"}
            </h2>
            <div class="ca-table-wrap">
              <table class="ca-data-table">
                <thead>
                  <tr>
                    <th>{if @kind == "firm", do: "Employer", else: "Firm"}</th>
                    <th class="ca-amount">Firm says received</th>
                    <th class="ca-amount">Employer says paid</th>
                    <th class="ca-amount">Quarters agreeing</th>
                  </tr>
                </thead>
                <tbody>
                  <tr :for={p <- @filer.pairs}>
                    <td><.counterparty kind={@kind} pair={p} /></td>
                    <td class="ca-amount">
                      {if p.firm_says, do: money(p.firm_says), else: "—"}
                    </td>
                    <td class="ca-amount">
                      {if p.employer_says, do: money(p.employer_says), else: "—"}
                    </td>
                    <td class="ca-amount">{p.agree} of {p.periods}</td>
                  </tr>
                </tbody>
              </table>
            </div>
          </section>

          <section class="space-y-2" id="lobbying-filings">
            <h2 class="text-lg font-semibold">Filings</h2>
            <div class="ca-table-wrap">
              <table class="ca-data-table">
                <thead>
                  <tr>
                    <th>Period</th>
                    <th>Form</th>
                    <th class="ca-amount">Our sum</th>
                    <th class="ca-amount">Filing's own total</th>
                    <th>PDF</th>
                  </tr>
                </thead>
                <tbody>
                  <tr :for={f <- @filer.filings}>
                    <td>{f.from_date} to {f.thru_date}</td>
                    <td>
                      {f.form_type}<span :if={f.amend_id > 0}> · amendment {f.amend_id}</span>
                    </td>
                    <td class="ca-amount">{money(f.total)}</td>
                    <td class="ca-amount">
                      {if f.summary, do: money(f.summary), else: "not in export"}
                    </td>
                    <td>
                      <a href={f.pdf_url} target="_blank" rel="noopener">PDF</a>
                    </td>
                  </tr>
                </tbody>
              </table>
            </div>
          </section>
        <% end %>
      </main>
    </Layouts.app>
    """
  end

  attr :kind, :string, required: true
  attr :pair, :map, required: true

  defp counterparty(%{kind: "firm"} = assigns) do
    ~H"""
    <.link
      :if={@pair.employer_filer_id}
      navigate={~p"/lobbying/employers/#{@pair.employer_filer_id}"}
      class="link"
      title={@pair.employer_name}
    >{shorten(@pair.employer_name)}</.link>
    <span :if={!@pair.employer_filer_id} title="Not matched to an employer's own filing">{shorten(
      @pair.employer_name
    )}</span>
    """
  end

  defp counterparty(assigns) do
    ~H"""
    <.link
      :if={@pair.firm_filer_id}
      navigate={~p"/lobbying/firms/#{@pair.firm_filer_id}"}
      class="link"
      title={@pair.firm_name}
    >{shorten(@pair.firm_name)}</.link>
    <span :if={!@pair.firm_filer_id} title="Not matched to a firm's own filing">{shorten(
      @pair.firm_name
    )}</span>
    """
  end

  defp filer_path("firm", id), do: ~p"/lobbying/firms/#{id}"
  defp filer_path("employer", id), do: ~p"/lobbying/employers/#{id}"
  defp list_path("firm", page), do: ~p"/lobbying/firms?page=#{page}"
  defp list_path("employer", page), do: ~p"/lobbying/employers?page=#{page}"
end
