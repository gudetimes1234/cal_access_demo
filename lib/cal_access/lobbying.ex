defmodule CalAccess.Lobbying do
  @moduledoc """
  Lobbying payments, 2023-2024 (docs/rules.md "Lobbying"). Two statements of
  the same money: firms report what they received (Form 625), employers
  report what they paid (Form 635). Both are shown; they are never added
  together.
  """

  alias CalAccess.Repo
  import CalAccess.Search, only: [cents_to_decimal: 1]

  @page_size 50
  @pdf_url_format "https://cal-access.sos.ca.gov/PDFGen/pdfgen.prg?filingid=~s&amendid=~s"

  def page_size, do: @page_size

  @doc "Firms or employers, largest first. kind is \"firm\" or \"employer\"."
  def filers(kind, opts \\ []) when kind in ["firm", "employer"] do
    page = Keyword.get(opts, :page, 1)
    limit = Keyword.get(opts, :limit, @page_size)
    offset = (page - 1) * limit

    %{rows: rows} =
      Repo.query!(
        """
        SELECT filer_id, name, total_cents, other_side_cents, counterparties, filings_n, latest_rpt
        FROM lobby_filers WHERE kind = ? AND total_cents > 0
        ORDER BY total_cents DESC, name LIMIT ? OFFSET ?
        """,
        [kind, limit + 1, offset]
      )

    {shown, more} = Enum.split(rows, limit)
    %{rows: Enum.map(shown, &filer_row(kind, &1)), page: page, more?: more != []}
  end

  @doc "One firm or employer with its counterparties, or nil."
  def filer(kind, filer_id) when kind in ["firm", "employer"] do
    %{rows: rows} =
      Repo.query!(
        """
        SELECT filer_id, name, total_cents, other_side_cents, counterparties, filings_n, latest_rpt
        FROM lobby_filers WHERE kind = ? AND filer_id = ?
        """,
        [kind, filer_id]
      )

    case rows do
      [row] ->
        f = filer_row(kind, row)
        Map.merge(f, %{pairs: pairs(kind, filer_id), filings: filings(filer_id)})

      [] ->
        nil
    end
  end

  # Both sides' statements per counterparty, largest first.
  defp pairs("firm", filer_id), do: pairs_sql("firm_filer_id", filer_id)
  defp pairs("employer", filer_id), do: pairs_sql("employer_filer_id", filer_id)

  defp pairs_sql(col, filer_id) do
    %{rows: rows} =
      Repo.query!(
        """
        SELECT firm_filer_id, firm_name, employer_filer_id, employer_name,
               firm_side_cents, employer_side_cents, periods_n, agree_n
        FROM lobby_pairs WHERE #{col} = ?
        ORDER BY max(coalesce(firm_side_cents, 0), coalesce(employer_side_cents, 0)) DESC
        """,
        [filer_id]
      )

    Enum.map(rows, fn [ffid, fname, efid, ename, fc, ec, n, agree] ->
      %{
        firm_filer_id: ffid,
        firm_name: fname,
        employer_filer_id: efid,
        employer_name: ename,
        firm_says: fc && cents_to_decimal(fc),
        employer_says: ec && cents_to_decimal(ec),
        periods: n,
        agree: agree
      }
    end)
  end

  defp filings(filer_id) do
    %{rows: rows} =
      Repo.query!(
        """
        SELECT filing_id, amend_id, form_type, from_date, thru_date, rpt_date, rows_n, total_cents, summary_cents
        FROM lobby_filings WHERE filer_id = ? ORDER BY thru_date DESC, filing_id DESC
        """,
        [filer_id]
      )

    Enum.map(rows, fn [fid, amend, form, from, thru, rpt, n, total, summary] ->
      %{
        filing_id: fid,
        amend_id: amend,
        form_type: form,
        from_date: from,
        thru_date: thru,
        rpt_date: rpt,
        rows: n,
        total: cents_to_decimal(total),
        summary: summary && cents_to_decimal(summary),
        pdf_url: pdf_url(fid, amend)
      }
    end)
  end

  @doc "Section-wide numbers for the index and status pages."
  def summary do
    %{rows: [[firm_rows, firm_filings, firm_cents, emp_rows, emp_filings, emp_cents]]} =
      Repo.query!(
        """
        SELECT count(*) FILTER (WHERE side = 'firm'), count(DISTINCT filing_id) FILTER (WHERE side = 'firm'),
               coalesce(sum(amount_cents) FILTER (WHERE side = 'firm'), 0),
               count(*) FILTER (WHERE side = 'employer'), count(DISTINCT filing_id) FILTER (WHERE side = 'employer'),
               coalesce(sum(amount_cents) FILTER (WHERE side = 'employer'), 0)
        FROM lobby_payments
        """,
        []
      )

    %{rows: [[firms, employers]]} =
      Repo.query!(
        "SELECT count(*) FILTER (WHERE kind = 'firm' AND total_cents > 0), count(*) FILTER (WHERE kind = 'employer' AND total_cents > 0) FROM lobby_filers",
        []
      )

    %{rows: [[periods, agree, both]]} =
      Repo.query!(
        "SELECT coalesce(sum(periods_n), 0), coalesce(sum(agree_n), 0), coalesce(sum(firm_side_cents IS NOT NULL AND employer_side_cents IS NOT NULL), 0) FROM lobby_pairs",
        []
      )

    %{rows: excluded} =
      Repo.query!(
        "SELECT reason, filings_n, rows_n, cents FROM lobby_excluded ORDER BY cents DESC",
        []
      )

    %{
      firm_rows: firm_rows,
      firm_filings: firm_filings,
      firm_total: cents_to_decimal(firm_cents),
      employer_rows: emp_rows,
      employer_filings: emp_filings,
      employer_total: cents_to_decimal(emp_cents),
      firms: firms,
      employers: employers,
      periods: periods,
      agree: agree,
      pairs_both_sides: both,
      match_rate: if(periods > 0, do: Float.round(agree * 100 / periods, 1), else: nil),
      excluded:
        Enum.map(excluded, fn [r, f, n, c] ->
          %{reason: r, filings: f, rows: n, total: cents_to_decimal(c)}
        end)
    }
  end

  def pdf_url(filing_id, amend_id) do
    @pdf_url_format |> :io_lib.format([filing_id, to_string(amend_id)]) |> IO.iodata_to_binary()
  end

  defp filer_row(kind, [fid, name, total, other, counterparties, filings_n, latest]) do
    %{
      filer_id: fid,
      kind: kind,
      name: name,
      total: cents_to_decimal(total),
      other_side: other && cents_to_decimal(other),
      counterparties: counterparties,
      filings_n: filings_n,
      latest_rpt: latest
    }
  end
end
