defmodule CalAccess.FilingHistory do
  @moduledoc """
  The real site's "Electronic Filings" list: every filing a committee or
  candidate has submitted, newest first, every amendment its own row.

  Source (docs/rules.md, "Filing history"): `FILER_FILINGS_CD`, the one
  per-filer index with an amendment number (`FILING_SEQUENCE`). `STMNT_TYPE`
  10005 ("LOG") / 10006 ("LOG/AMENDMENT") rows are excluded -- internal
  index bookkeeping, not filings with real content (checked against
  `CVR_CAMPAIGN_DISCLOSURE_CD`: 72 of 838,583 such rows have any cover-page
  row at all). `is_latest` flags the row with the highest `amend_id` for
  each `filing_id`.

  Filer ids resolve through `CalAccess.FilerRegistry` first (docs/sections.md
  "Filer ids") so a legacy cover-page id and the canonical id both work.

  Only filings since 2015-01-01 are loaded (docs/decisions.md): the full
  history measured 238.9 MB across the table and its indexes, over the
  150 MB section budget. Older filings are not in this file at all --
  `older_cutoff/0` is the date shown to the visitor.
  """

  @doc "The date before which filings are not loaded (docs/decisions.md)."
  def older_cutoff, do: ~D[2015-01-01]

  alias CalAccess.FilerRegistry
  alias CalAccess.Paging
  alias CalAccess.Repo

  @per_page 50

  @pdf_url_format "https://cal-access.sos.ca.gov/PDFGen/pdfgen.prg?filingid=~s&amendid=~s"

  # Form titles (reference/<form>.txt, CalAccessTablesWeb.txt). Codes not
  # listed here fall back to a generic "Form <n>" label -- never a guessed
  # official title.
  @form_titles %{
    "F400" => "Statement of Organization (Slate Mailer Organization)",
    "F401" => "Slate Mailer Organization Campaign Statement",
    "F402" => "Statement of Termination (Slate Mailer Organization)",
    "F405" => "Amendment to Campaign Disclosure Statement",
    "F410" => "Statement of Organization (Recipient Committee)",
    "F410 AT" => "Statement of Organization (Recipient Committee) Attachment",
    "F415" => "Statement of Termination (Recipient Committee)",
    "F420" => "Statement of Organization (Amendment)",
    "F425" => "Semi-Annual Statement of No Activity",
    "F450" => "Recipient Committee Campaign Statement — Short Form",
    "F460" => "Recipient Committee Campaign Statement",
    "F461" => "Major Donor and Independent Expenditure Committee Campaign Statement",
    "F465" => "Supplemental Independent Expenditure Report",
    "F470" => "Officeholder and Candidate Campaign Statement — Short Form",
    "F490" => "Officeholder/Candidate Short Form Amendment",
    "F495" => "Supplemental Preelection Campaign Statement",
    "F496" => "Late Independent Expenditure Report",
    "F497" => "Late Contribution Report",
    "F498" => "Slate Mailer Late Payment Report",
    "F501" => "Candidate Intention Statement",
    "F511" => "Paid Spokesperson Report",
    "F601" => "Lobbying Firm Registration Statement",
    "F602" => "Lobbying Firm Activity Authorization",
    "F603" => "Lobbyist Employer or Lobbying Coalition Registration Statement",
    "F604" => "Lobbyist Certification Statement",
    "F605" => "Amendment to Registration (Lobbying Firm, Lobbyist Employer, Lobbyist)",
    "F606" => "Notice of Termination (Lobbying)",
    "F607" => "Notice of Withdrawal (Lobbying)",
    "F615" => "Lobbyist Report",
    "F625" => "Report of Lobbying Firm",
    "F630" => "Attachment — Payments Made to Lobbying Coalitions",
    "F635" => "Report of Lobbyist Employer / Report of Lobbying Coalition",
    "F640" => "Attachment — Other Payments to Influence (Governmental Agencies)",
    "F645" =>
      "Report of Person Spending $5,000 or More to Influence Legislative or Administrative Action"
  }

  @doc "Decoded form title for display, e.g. \"Form 460 — Recipient Committee Campaign Statement\"."
  def form_label(nil), do: "(no form on record)"

  def form_label(form_id) do
    case Map.fetch(@form_titles, form_id) do
      {:ok, title} -> "#{display_form(form_id)} — #{title}"
      :error -> display_form(form_id)
    end
  end

  defp display_form(form_id) do
    "Form " <> String.trim_leading(form_id, "F")
  end

  @doc "URL for the PDF of one (filing_id, amend_id)."
  def pdf_url(filing_id, amend_id) do
    @pdf_url_format
    |> :io_lib.format([filing_id, to_string(amend_id)])
    |> IO.iodata_to_binary()
  end

  @doc """
  Returns `%{filer_id, rows, page, per_page, total_pages, total_count}` for
  the given filer id (resolved through `CalAccess.FilerRegistry` first),
  newest filing_date first. Never raises for an id with no rows: rows == []
  with total_count == 0 ("we don't have this" is shown by the caller, not
  a guessed zero that looks the same as "no filings").
  """
  def for_filer(filer_id, page \\ 1) when is_binary(filer_id) do
    canonical = FilerRegistry.resolve(filer_id)

    total_count = count(canonical)
    paging = Paging.page(total_count, page, @per_page)

    sql = """
    SELECT filing_id, amend_id, form_id, period_id, rpt_start, rpt_end, rpt_date, filing_date, is_latest
    FROM filing_history_entries
    WHERE filer_id = ?
    ORDER BY filing_date DESC, filing_id DESC, amend_id DESC
    LIMIT ? OFFSET ?
    """

    %{rows: rows} = Repo.query!(sql, [canonical, paging.per_page, paging.offset])

    Map.merge(paging, %{filer_id: canonical, rows: Enum.map(rows, &row_to_entry/1)})
  end

  defp count(filer_id) do
    %{rows: [[n]]} =
      Repo.query!("SELECT count(*) FROM filing_history_entries WHERE filer_id = ?", [filer_id])

    n
  end

  defp row_to_entry([
         filing_id,
         amend_id,
         form_id,
         period_id,
         rpt_start,
         rpt_end,
         rpt_date,
         filing_date,
         is_latest
       ]) do
    %{
      filing_id: filing_id,
      amend_id: amend_id,
      form_id: form_id,
      form_label: form_label(form_id),
      period_id: period_id,
      rpt_start: rpt_start,
      rpt_end: rpt_end,
      rpt_date: rpt_date,
      filing_date: filing_date,
      is_latest: is_latest == 1,
      pdf_url: pdf_url(filing_id, amend_id)
    }
  end
end
