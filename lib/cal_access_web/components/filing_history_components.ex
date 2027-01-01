defmodule CalAccessWeb.FilingHistoryComponents do
  @moduledoc """
  Shared filing-history UI: a `<.filing_list>` table used on the committee
  page (`CalAccessWeb.CommitteeLive`) and the full-list page
  (`CalAccessWeb.FilingHistoryLive`), and wired into `/candidates/:id` at
  merge time by another builder -- do not edit candidate files from here,
  only this component and its context module, `CalAccess.FilingHistory`.
  """
  use Phoenix.Component
  import CalAccessWeb.CoreComponents, only: [pager: 1]

  attr :rows, :list, required: true
  attr :paging, :map, required: true
  attr :page_event, :string, default: "filing_history_page"
  attr :id, :string, default: "filing-history-list"

  def filing_list(assigns) do
    ~H"""
    <div id={@id} class="space-y-3">
      <div :if={@rows == []} class="text-sm opacity-70">
        No filings on record.
      </div>

      <%!-- Phones: one card per filing, every column kept (never hidden). --%>
      <ul :if={@rows != []} class="sm:hidden text-sm space-y-2" id={"#{@id}-cards"}>
        <li :for={f <- @rows} class="border rounded p-2 space-y-0.5">
          <div class="font-medium">
            {f.filing_id}<span :if={f.amend_id > 0}>/{f.amend_id}</span> &middot; {f.form_label}
          </div>
          <div>
            Period: <span :if={f.rpt_start && f.rpt_end}>{f.rpt_start} to {f.rpt_end}</span>
            <span :if={!f.rpt_start || !f.rpt_end} class="opacity-50">—</span>
          </div>
          <div>Filed: {f.rpt_date || f.filing_date || "—"}</div>
          <div>
            Latest? {if f.is_latest, do: "yes", else: "no, amended"} &middot;
            <.link href={f.pdf_url} target="_blank" class="link">PDF</.link>
          </div>
        </li>
      </ul>

      <table :if={@rows != []} class="hidden sm:table text-sm w-full">
        <thead>
          <tr class="text-left opacity-70">
            <th class="pr-3">Filing</th>
            <th class="pr-3">Form</th>
            <th class="pr-3">Period</th>
            <th class="pr-3">Filed</th>
            <th class="pr-3">Latest?</th>
            <th>PDF</th>
          </tr>
        </thead>
        <tbody>
          <tr :for={f <- @rows} class="border-t">
            <td class="pr-3 whitespace-nowrap">
              {f.filing_id}<span :if={f.amend_id > 0}>/{f.amend_id}</span>
            </td>
            <td class="pr-3">{f.form_label}</td>
            <td class="pr-3 whitespace-nowrap">
              <span :if={f.rpt_start && f.rpt_end}>{f.rpt_start} to {f.rpt_end}</span>
              <span :if={!f.rpt_start || !f.rpt_end} class="opacity-50">—</span>
            </td>
            <td class="pr-3 whitespace-nowrap">{f.rpt_date || f.filing_date || "—"}</td>
            <td class="pr-3">{if f.is_latest, do: "yes", else: "no, amended"}</td>
            <td><.link href={f.pdf_url} target="_blank" class="link">PDF</.link></td>
          </tr>
        </tbody>
      </table>

      <.pager page={@paging.page} total_pages={@paging.total_pages} event={@page_event} />
    </div>
    """
  end
end
