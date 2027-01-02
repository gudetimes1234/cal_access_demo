defmodule CalAccess.MoneyOut do
  @moduledoc """
  Spending, contributions made, and cash on hand for a committee
  (`filer_id`) -- the three things `CalAccess.Filers`' committee page does
  not cover. See docs/rules.md "Money out" for the counting rule.

  Unlike `CalAccess.Filers`, this section never joins against `filings`:
  that table only holds filings that had a gift in them, and 3,723 of
  11,719 in-cycle spending filings (31.8%) never made a gift. The filing
  set here is derived straight from the cover pages
  (priv/sections/20_money_out/load.sql), and `filer_id` is stored directly
  on each row.

  Schedule G ("payments by agent") rows are loaded and shown, but never
  added into the spending sum: a subvendor payment may be itemized on
  Schedule E **or** G, never required on both (Form 460 instructions,
  Schedule G), so adding both risks double-counting.

  Cash on hand is shown per filing, never summed across filings -- Line 16
  is a point-in-time balance, not a period total.
  """

  alias CalAccess.Repo
  alias CalAccess.Search
  alias CalAccess.Paging

  @spending_per_page 10
  @contributions_per_page 10
  @cash_per_page 10

  @pdf_url_format "https://cal-access.sos.ca.gov/PDFGen/pdfgen.prg?filingid=~s&amendid=~s"

  @doc "Itemized Schedule E/G payments for `filer_id`, newest first."
  def spending(filer_id, page \\ 1) when is_binary(filer_id) do
    %{rows: [[total_count]]} =
      Repo.query!("SELECT count(*) FROM expenditures WHERE filer_id = ? AND schedule = 'E'", [
        filer_id
      ])

    p = Paging.page(total_count, page, @spending_per_page)

    %{rows: [[sum_cents]]} =
      Repo.query!(
        "SELECT coalesce(sum(amount_cents), 0) FROM expenditures WHERE filer_id = ? AND schedule = 'E'",
        [
          filer_id
        ]
      )

    rows_sql = """
    SELECT amount_cents, expn_date, payee_naml, payee_namf, payee_city, payee_st,
           expn_code, expn_code_label, description, filing_id, amend_id, schedule
    FROM expenditures
    WHERE filer_id = ? AND schedule = 'E'
    ORDER BY expn_date DESC NULLS LAST, id DESC
    LIMIT ? OFFSET ?
    """

    %{rows: rows} = Repo.query!(rows_sql, [filer_id, p.per_page, p.offset])

    agent_rows_sql = """
    SELECT amount_cents, expn_date, payee_naml, payee_namf, payee_city, payee_st,
           expn_code, expn_code_label, description, filing_id, amend_id, schedule
    FROM expenditures
    WHERE filer_id = ? AND schedule = 'G'
    ORDER BY expn_date DESC NULLS LAST, id DESC
    LIMIT ?
    """

    %{rows: agent_rows} = Repo.query!(agent_rows_sql, [filer_id, @spending_per_page])

    %{
      page: p.page,
      per_page: p.per_page,
      total_pages: p.total_pages,
      total_count: total_count,
      sum: Search.cents_to_decimal(sum_cents),
      rows: Enum.map(rows, &row_to_payment/1),
      agent_rows: Enum.map(agent_rows, &row_to_payment/1)
    }
  end

  defp row_to_payment([
         cents,
         date,
         naml,
         namf,
         city,
         st,
         code,
         code_label,
         desc,
         filing_id,
         amend_id,
         schedule
       ]) do
    %{
      amount: Search.cents_to_decimal(cents),
      expn_date: date,
      payee: [namf, naml] |> Enum.reject(&(&1 in [nil, ""])) |> Enum.join(" "),
      city: city,
      state: st,
      expn_code: code,
      expn_code_label: code_label,
      description: desc,
      filing_id: filing_id,
      amend_id: amend_id,
      schedule: schedule,
      pdf_url: pdf_url(filing_id, amend_id)
    }
  end

  @doc """
  Per filing: the Schedule D totals the committee itself reported (SMRY
  Lines 1-3) next to the sum of the Schedule D rows we loaded for that
  filing. Newest first, capped at 50 filings. Never summed across filings.
  """
  def schedule_d_totals(filer_id) when is_binary(filer_id) do
    sql = """
    SELECT filing_id, amend_id, rpt_date, from_date, thru_date,
           reported_itemized_cents, reported_unitemized_cents, reported_total_cents,
           our_itemized_cents, our_row_count
    FROM schedule_d_totals
    WHERE filer_id = ?
    ORDER BY rpt_date DESC NULLS LAST, filing_id DESC
    LIMIT 50
    """

    %{rows: rows} = Repo.query!(sql, [filer_id])

    Enum.map(rows, fn [filing_id, amend_id, rpt_date, from_date, thru_date, ri, ru, rt, ours, n] ->
      %{
        filing_id: filing_id,
        amend_id: amend_id,
        rpt_date: rpt_date,
        from_date: from_date,
        thru_date: thru_date,
        reported_itemized: ri && Search.cents_to_decimal(ri),
        reported_unitemized: ru && Search.cents_to_decimal(ru),
        reported_total: rt && Search.cents_to_decimal(rt),
        our_itemized: Search.cents_to_decimal(ours),
        our_row_count: n,
        matches?: ri == ours,
        pdf_url: pdf_url(filing_id, amend_id)
      }
    end)
  end

  @doc "Schedule D rows (contributions/independent expenditures made) for `filer_id`, newest first."
  def contributions_made(filer_id, page \\ 1) when is_binary(filer_id) do
    %{rows: [[total_count]]} =
      Repo.query!("SELECT count(*) FROM contributions_made WHERE filer_id = ?", [filer_id])

    p = Paging.page(total_count, page, @contributions_per_page)

    %{rows: [[sum_cents]]} =
      Repo.query!(
        "SELECT coalesce(sum(amount_cents), 0) FROM contributions_made WHERE filer_id = ?",
        [
          filer_id
        ]
      )

    rows_sql = """
    SELECT amount_cents, expn_date, recipient_naml, recipient_namf, recipient_cmte_id,
           support_oppose, description, filing_id, amend_id
    FROM contributions_made
    WHERE filer_id = ?
    ORDER BY expn_date DESC NULLS LAST, id DESC
    LIMIT ? OFFSET ?
    """

    %{rows: rows} = Repo.query!(rows_sql, [filer_id, p.per_page, p.offset])

    %{
      page: p.page,
      per_page: p.per_page,
      total_pages: p.total_pages,
      total_count: total_count,
      sum: Search.cents_to_decimal(sum_cents),
      rows: Enum.map(rows, &row_to_contribution_made/1)
    }
  end

  defp row_to_contribution_made([
         cents,
         date,
         naml,
         namf,
         cmte_id,
         sup_opp,
         desc,
         filing_id,
         amend_id
       ]) do
    %{
      amount: Search.cents_to_decimal(cents),
      expn_date: date,
      recipient: [namf, naml] |> Enum.reject(&(&1 in [nil, ""])) |> Enum.join(" "),
      recipient_cmte_id: cmte_id,
      support_oppose: sup_opp,
      description: desc,
      filing_id: filing_id,
      amend_id: amend_id,
      pdf_url: pdf_url(filing_id, amend_id)
    }
  end

  @doc "Cash on hand, one row per Form 460 filing, newest first."
  def cash_on_hand(filer_id, page \\ 1) when is_binary(filer_id) do
    %{rows: [[total_count]]} =
      Repo.query!("SELECT count(*) FROM cash_on_hand WHERE filer_id = ?", [filer_id])

    p = Paging.page(total_count, page, @cash_per_page)

    rows_sql = """
    SELECT filing_id, amend_id, rpt_date, from_date, thru_date,
           beginning_cash_cents, cash_payments_cents, ending_cash_cents,
           total_contributions_period_cents, total_contributions_calendar_cents,
           total_expenditures_period_cents, total_expenditures_calendar_cents
    FROM cash_on_hand
    WHERE filer_id = ?
    ORDER BY rpt_date DESC NULLS LAST, filing_id DESC
    LIMIT ? OFFSET ?
    """

    %{rows: rows} = Repo.query!(rows_sql, [filer_id, p.per_page, p.offset])

    %{
      page: p.page,
      per_page: p.per_page,
      total_pages: p.total_pages,
      total_count: total_count,
      rows: Enum.map(rows, &row_to_cash/1)
    }
  end

  defp row_to_cash([
         filing_id,
         amend_id,
         rpt_date,
         from_date,
         thru_date,
         beginning_cents,
         cash_payments_cents,
         ending_cents,
         ctb_period_cents,
         ctb_calendar_cents,
         exp_period_cents,
         exp_calendar_cents
       ]) do
    %{
      filing_id: filing_id,
      amend_id: amend_id,
      rpt_date: rpt_date,
      from_date: from_date,
      thru_date: thru_date,
      beginning_cash: Search.cents_to_decimal(beginning_cents),
      cash_payments: Search.cents_to_decimal(cash_payments_cents),
      ending_cash: Search.cents_to_decimal(ending_cents),
      contributions_this_period: Search.cents_to_decimal(ctb_period_cents),
      contributions_calendar_year: Search.cents_to_decimal(ctb_calendar_cents),
      expenditures_this_period: Search.cents_to_decimal(exp_period_cents),
      expenditures_calendar_year: Search.cents_to_decimal(exp_calendar_cents),
      pdf_url: pdf_url(filing_id, amend_id)
    }
  end

  @doc """
  Total itemized Schedule E spending for `filer_id` or its legacy xref --
  the same two-id pattern `CalAccess.Candidates.gift_total/1` uses, so a
  candidate's committee list and that committee's own page never disagree
  (checked on committee `1457476`: `$1,762.95` on both).
  """
  def spending_sum(filer_id) when is_binary(filer_id) do
    sql = """
    SELECT coalesce(sum(amount_cents), 0) FROM expenditures
    WHERE schedule = 'E' AND (filer_id = ? OR filer_id IN (SELECT xref_id FROM filer_xrefs WHERE filer_id = ?))
    """

    %{rows: [[cents]]} = Repo.query!(sql, [filer_id, filer_id])
    Search.cents_to_decimal(cents)
  end

  @doc """
  The newest `cash_on_hand` row (by `rpt_date`) for `filer_id` or its
  legacy xref, as `%{amount: Decimal, rpt_date: iso, thru_date: iso}`, or
  `nil`. Same two-id pattern as `spending_sum/1` (checked on committee
  `1457476`: `$3,766.65` as of 2023-08-29 on both). `thru_date` is the end
  of the reporting period the balance belongs to -- what a reader should
  read as "cash as of" -- `rpt_date` is only when the filing itself was
  filed.
  """
  # Same row `cash_on_hand/2` puts first on the committee page: a committee
  # can file several reports on one day (Castillo filed three on 2025-04-25
  # covering different periods), so the tie-break on filing_id matters --
  # without it the candidate page showed $28,745.95 where the committee page
  # showed $8,877.42 for the same committee.
  def latest_cash(filer_id) when is_binary(filer_id) do
    sql = """
    SELECT ending_cash_cents, rpt_date, thru_date FROM cash_on_hand
    WHERE filer_id = ? OR filer_id IN (SELECT xref_id FROM filer_xrefs WHERE filer_id = ?)
    ORDER BY rpt_date DESC NULLS LAST, filing_id DESC
    LIMIT 1
    """

    case Repo.query!(sql, [filer_id, filer_id]) do
      %{rows: [[cents, rpt_date, thru_date]]} ->
        %{amount: Search.cents_to_decimal(cents), rpt_date: rpt_date, thru_date: thru_date}

      _ ->
        nil
    end
  end

  defp pdf_url(filing_id, amend_id) do
    :io_lib.format(@pdf_url_format, [to_string(filing_id), to_string(amend_id)])
    |> IO.iodata_to_binary()
  end
end
