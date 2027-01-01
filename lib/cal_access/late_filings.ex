defmodule CalAccess.LateFilings do
  @moduledoc """
  Late / 24-hour filings, 2023-2024 cycle: Form 497 (late contributions
  received/made), Form 496 (late independent expenditures), Form 498
  (slate mailer late payments). See priv/sections/40_late_filings and
  docs/rules.md ("Late filings") for how these tables were built.

  These amounts overlap by design with a later Form 460 Schedule A gift
  (the same contribution can be disclosed both on a fast Form 497 and,
  later, on the regular Form 460) -- they are NEVER added into a
  committee's gift subtotal (`CalAccess.Filers`), and every number here
  carries "not yet checked against official filings".
  """

  alias CalAccess.Paging
  alias CalAccess.Repo
  alias CalAccess.Search

  # /late lists site-wide; committee-page blocks show 10 like every other section.
  @per_page 25
  @committee_per_page 10

  @pdf_url_format "https://cal-access.sos.ca.gov/PDFGen/pdfgen.prg?filingid=~s&amendid=~s"

  @doc "Newest-first page of late contributions (Form 497), all committees."
  def recent_contributions(page \\ 1), do: recent(:late_contributions, page, &contribution_row/1)

  @doc "Newest-first page of late independent expenditures (Form 496), all committees."
  def recent_independent_expenditures(page \\ 1),
    do: recent(:late_independent_expenditures, page, &ie_row/1)

  @doc "Newest-first page of slate mailer late payments (Form 498), all committees."
  def recent_slate_mailer_payments(page \\ 1),
    do: recent(:late_slate_mailer_payments, page, &slate_row/1)

  @doc "Newest-first page of late contributions for one committee (filer_id)."
  def committee_contributions(filer_id, page \\ 1) when is_binary(filer_id),
    do: for_filer(:late_contributions, filer_id, page, &contribution_row/1)

  @doc "Newest-first page of late independent expenditures for one committee (filer_id)."
  def committee_independent_expenditures(filer_id, page \\ 1) when is_binary(filer_id),
    do: for_filer(:late_independent_expenditures, filer_id, page, &ie_row/1)

  @doc "Newest-first page of slate mailer late payments for one committee (filer_id)."
  def committee_slate_mailer_payments(filer_id, page \\ 1) when is_binary(filer_id),
    do: for_filer(:late_slate_mailer_payments, filer_id, page, &slate_row/1)

  defp recent(table, page, row_fn) do
    %{rows: [[total_count]]} = Repo.query!("SELECT count(*) FROM #{table}")
    p = Paging.page(total_count, page, @per_page)

    sql = """
    SELECT * FROM #{table}
    ORDER BY rpt_date DESC, filing_id DESC, amend_id DESC, line_item
    LIMIT ? OFFSET ?
    """

    %{rows: rows, columns: cols} = Repo.query!(sql, [p.per_page, p.offset])
    Map.put(p, :rows, Enum.map(rows, &row_fn.(Enum.zip(cols, &1) |> Map.new())))
  end

  defp for_filer(table, filer_id, page, row_fn) do
    %{rows: [[total_count]]} =
      Repo.query!("SELECT count(*) FROM #{table} WHERE filer_id = ?", [filer_id])

    p = Paging.page(total_count, page, @committee_per_page)

    sql = """
    SELECT * FROM #{table} WHERE filer_id = ?
    ORDER BY rpt_date DESC, filing_id DESC, amend_id DESC, line_item
    LIMIT ? OFFSET ?
    """

    %{rows: rows, columns: cols} = Repo.query!(sql, [filer_id, p.per_page, p.offset])
    Map.put(p, :rows, Enum.map(rows, &row_fn.(Enum.zip(cols, &1) |> Map.new())))
  end

  defp contribution_row(r) do
    %{
      filing_id: r["filing_id"],
      amend_id: r["amend_id"],
      form_type: r["form_type"],
      direction: if(r["form_type"] == "F497P1", do: :received, else: :made),
      filer_id: r["filer_id"],
      filer_naml: r["filer_naml"],
      other_naml: r["other_naml"],
      amount: Search.cents_to_decimal(r["amount_cents"]),
      ctrib_date: r["ctrib_date"],
      rpt_date: r["rpt_date"],
      pdf_url: pdf_url(r["filing_id"], r["amend_id"])
    }
  end

  defp ie_row(r) do
    %{
      filing_id: r["filing_id"],
      amend_id: r["amend_id"],
      filer_id: r["filer_id"],
      filer_naml: r["filer_naml"],
      amount: Search.cents_to_decimal(r["amount_cents"]),
      exp_date: r["exp_date"],
      expn_dscr: r["expn_dscr"],
      cand_naml: r["cand_naml"],
      bal_name: r["bal_name"],
      sup_opp_cd: r["sup_opp_cd"],
      rpt_date: r["rpt_date"],
      pdf_url: pdf_url(r["filing_id"], r["amend_id"])
    }
  end

  defp slate_row(r) do
    %{
      filing_id: r["filing_id"],
      amend_id: r["amend_id"],
      filer_id: r["filer_id"],
      filer_naml: r["filer_naml"],
      kind: r["kind"],
      payor_naml: r["payor_naml"],
      amount: Search.cents_to_decimal(r["amount_cents"]),
      pmt_date: r["pmt_date"],
      cand_naml: r["cand_naml"],
      bal_name: r["bal_name"],
      sup_opp_cd: r["sup_opp_cd"],
      rpt_date: r["rpt_date"],
      pdf_url: pdf_url(r["filing_id"], r["amend_id"])
    }
  end

  defp pdf_url(filing_id, amend_id) do
    :io_lib.format(@pdf_url_format, [to_string(filing_id), to_string(amend_id)])
    |> IO.iodata_to_binary()
  end
end
