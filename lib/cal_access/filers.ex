defmodule CalAccess.Filers do
  @moduledoc """
  Committee pages: one filer's itemized gifts received, plus the totals
  that filer itself reported on `SMRY_CD`, read from the shipped SQLite
  file.

  Amendments: a filing's `filings` row already holds the winning
  `amend_id` (the same resolution the ingest pipeline uses); the
  `filing_totals` table was built (03_load_sqlite.sql) by joining SMRY_CD
  on that exact `(filing_id, amend_id)`, never a separately-computed
  "latest SMRY" pair. Checked directly against the Parquet lake (filing
  2827541: Schedule A Line 1/2 differ between amend_id 0 and 1 by $200 each
  way, but Line 3 -- the total -- is identical; amend_id tracks 1:1 with
  the cover page's own amendment, not some separate SMRY-only sequence).

  Itemized vs. reported totals, per Form 460 (`cal_format_201.pdf`,
  "Schedule A Summary" / form text): SMRY `FORM_TYPE='A'` (monetary) and
  `'C'` (nonmonetary), `LINE_ITEM`:
    1 = itemized contributions this period
    2 = unitemized contributions (<$100) this period
    3 = total contributions this period (1 + 2)
  All three are "this period" only (`AMOUNT_A`). The `F460` summary-page
  row, which carries both this-period and year-to-date columns, is never
  loaded into `filing_totals`, so the two are never at risk of being summed
  together.

  Never: a page reading `SMRY_CD` numbers never gets called the
  committee's "total raised" -- it's the one number the committee itself
  reported, shown next to, not combined with, what this pipeline loaded.
  """

  alias CalAccess.Repo
  alias CalAccess.Search

  @gifts_per_page 10
  @filings_per_page 10

  @pdf_url_format "https://cal-access.sos.ca.gov/PDFGen/pdfgen.prg?filingid=~s&amendid=~s"

  @doc """
  Returns `{:ok, %{filer_id, name, gifts: ..., filings: ...}}` for the
  given `filer_id`, or `{:error, :not_found}`.

  `opts`: `:gifts_page` (default 1), `:filings_page` (default 1).
  """
  def committee(filer_id, opts \\ []) when is_binary(filer_id) do
    gifts_page = max(Keyword.get(opts, :gifts_page, 1), 1)
    filings_page = max(Keyword.get(opts, :filings_page, 1), 1)

    case committee_name(filer_id) do
      nil -> {:error, :not_found}
      name -> {:ok, build_committee(filer_id, name, gifts_page, filings_page)}
    end
  end

  defp committee_name(filer_id) do
    sql = """
    SELECT filer_naml FROM filings
    WHERE filer_id = ? AND filer_naml IS NOT NULL
    ORDER BY rpt_date DESC NULLS LAST
    LIMIT 1
    """

    case Repo.query!(sql, [filer_id]) do
      %{rows: [[name]]} -> name
      %{rows: []} -> nil
    end
  end

  defp build_committee(filer_id, name, gifts_page, filings_page) do
    %{
      filer_id: filer_id,
      name: name,
      gifts: fetch_gifts_page(filer_id, gifts_page),
      filings: fetch_filings_page(filer_id, filings_page)
    }
  end

  # ===================== Itemized gifts =====================
  # Paginated query plus a SEPARATE aggregate query for the total -- the
  # database sums every clean gift, not just the page we loaded, so a
  # committee with 121,000+ gifts (ActBlue California, the largest in this
  # cycle) never has all of them pulled into the app at once.

  defp fetch_gifts_page(filer_id, page) do
    offset = (page - 1) * @gifts_per_page

    clean_total = clean_total_sum(filer_id)
    total_count = gift_count(filer_id, flagged: false)
    flagged_count = gift_count(filer_id, flagged: true)

    rows_sql = """
    SELECT c.amount_cents, c.rcpt_date, c.ctrib_naml, c.ctrib_namf, c.filing_id, c.amend_id,
           c.unmatched_496_in_period, c.possible_duplicate_496, c.date_outside_period,
           (SELECT dm.donor_group_id FROM donor_group_members dm WHERE dm.contribution_id = c.id) AS donor_group_id,
           c.ctrib_city, c.ctrib_st, c.ctrib_emp, c.ctrib_occ, c.form_type, c.tran_id, f.rpt_date,
           ci.cmte_id, ci.filer_id
    FROM contributions c
    JOIN filings f ON f.filing_id = c.filing_id
    LEFT JOIN contributor_ids ci ON ci.contribution_id = c.id
    WHERE f.filer_id = ?
    ORDER BY c.rcpt_date DESC, c.id DESC
    LIMIT ? OFFSET ?
    """

    %{rows: rows} = Repo.query!(rows_sql, [filer_id, @gifts_per_page, offset])

    {clean, flagged} =
      rows
      |> Enum.map(&row_to_gift/1)
      |> Enum.split_with(&(&1.flag_label == nil))

    %{
      clean_total: clean_total,
      total_clean_count: total_count,
      total_flagged_count: flagged_count,
      page: page,
      per_page: @gifts_per_page,
      total_pages: max(ceil_div(total_count + flagged_count, @gifts_per_page), 1),
      clean: clean,
      flagged: flagged
    }
  end

  defp row_to_gift([
         cents,
         rcpt_date,
         naml,
         namf,
         filing_id,
         amend_id,
         unmatched,
         dup,
         typo,
         gid,
         city,
         state,
         emp,
         occ,
         form_type,
         tran_id,
         filed_date,
         cmte_id,
         cmte_filer_id
       ]) do
    flag_label =
      cond do
        unmatched == 1 -> "unmatched 496"
        dup == 1 -> "possible duplicate 496"
        true -> nil
      end

    %{
      amount: Search.cents_to_decimal(cents),
      rcpt_date: rcpt_date,
      filed_date: filed_date,
      date_may_be_typo: typo == 1,
      donor: [namf, naml] |> Enum.reject(&(&1 in [nil, ""])) |> Enum.join(" "),
      donor_group_id: gid,
      city: blank_to_nil(city),
      state: blank_to_nil(state),
      employer: blank_to_nil(emp),
      occupation: blank_to_nil(occ),
      type_label: gift_type_label(form_type),
      tran_id: blank_to_nil(tran_id),
      # The contributor's own committee ID as filed (RCPT_CD.CMTE_ID, via
      # the contributor_ids section), and the filer it resolves to through
      # filers/filer_xrefs -- nil when blank or unmatched. Never guessed.
      contributor_cmte_id: blank_to_nil(cmte_id),
      contributor_cmte_filer_id: blank_to_nil(cmte_filer_id),
      filing_id: filing_id,
      amend_id: amend_id,
      flag_label: flag_label,
      pdf_url: pdf_url(filing_id, amend_id)
    }
  end

  defp blank_to_nil(nil), do: nil
  defp blank_to_nil(""), do: nil
  defp blank_to_nil(s), do: s

  defp gift_type_label("A"), do: "Money"
  defp gift_type_label("C"), do: "Goods and services"
  defp gift_type_label(other), do: other

  defp clean_total_sum(filer_id) do
    sql = """
    SELECT coalesce(sum(c.amount_cents), 0)
    FROM contributions c
    JOIN filings f ON f.filing_id = c.filing_id
    WHERE f.filer_id = ?
      AND c.unmatched_496_in_period = 0 AND c.possible_duplicate_496 = 0
    """

    %{rows: [[cents]]} = Repo.query!(sql, [filer_id])
    Search.cents_to_decimal(cents)
  end

  defp gift_count(filer_id, flagged: flagged?) do
    flag_sql =
      if flagged?,
        do: "(c.unmatched_496_in_period = 1 OR c.possible_duplicate_496 = 1)",
        else: "(c.unmatched_496_in_period = 0 AND c.possible_duplicate_496 = 0)"

    sql = """
    SELECT count(*)
    FROM contributions c
    JOIN filings f ON f.filing_id = c.filing_id
    WHERE f.filer_id = ? AND #{flag_sql}
    """

    %{rows: [[count]]} = Repo.query!(sql, [filer_id])
    count
  end

  # ===================== Filings + their reported SMRY totals =====================

  defp fetch_filings_page(filer_id, page) do
    offset = (page - 1) * @filings_per_page

    %{rows: [[total_count]]} =
      Repo.query!("SELECT count(*) FROM filings WHERE filer_id = ?", [filer_id])

    rows_sql = """
    SELECT filing_id, amend_id, form_type, rpt_date, from_date, thru_date
    FROM filings
    WHERE filer_id = ?
    ORDER BY rpt_date DESC NULLS LAST, filing_id DESC
    LIMIT ? OFFSET ?
    """

    %{rows: rows} = Repo.query!(rows_sql, [filer_id, @filings_per_page, offset])

    page_filings =
      Enum.map(rows, fn [filing_id, amend_id, form_type, rpt_date, from_date, thru_date] ->
        %{
          filing_id: filing_id,
          amend_id: amend_id,
          form_type: form_type,
          rpt_date: rpt_date,
          from_date: from_date,
          thru_date: thru_date,
          pdf_url: pdf_url(filing_id, amend_id)
        }
      end)

    smry_by_filing = fetch_smry_totals_batch(page_filings)

    filings =
      Enum.map(page_filings, fn f -> Map.put(f, :smry, Map.get(smry_by_filing, f.filing_id)) end)

    %{
      page: page,
      per_page: @filings_per_page,
      total_pages: max(ceil_div(total_count, @filings_per_page), 1),
      total_count: total_count,
      rows: filings
    }
  end

  # One query for the whole page of filings. `filing_totals` holds only
  # the winning amendment's Schedule A/C lines 1-3 (see 03_load_sqlite.sql),
  # so joining on (filing_id, amend_id) from `filings` is exact.
  defp fetch_smry_totals_batch([]), do: %{}

  defp fetch_smry_totals_batch(page_filings) do
    placeholders = Enum.map_join(page_filings, ", ", fn _ -> "(?, ?)" end)
    params = Enum.flat_map(page_filings, fn f -> [f.filing_id, f.amend_id] end)

    sql = """
    SELECT filing_id, schedule, line_item, amount_cents
    FROM filing_totals
    WHERE (filing_id, amend_id) IN (VALUES #{placeholders})
    """

    %{rows: rows} = Repo.query!(sql, params)

    rows
    |> Enum.group_by(fn [filing_id, _schedule, _line, _cents] -> filing_id end)
    |> Map.new(fn {filing_id, rows} ->
      by_schedule_line =
        Map.new(rows, fn [_filing_id, schedule, line, cents] ->
          {{schedule, line}, Search.cents_to_decimal(cents)}
        end)

      a = %{
        itemized: by_schedule_line[{"A", 1}],
        unitemized: by_schedule_line[{"A", 2}],
        total: by_schedule_line[{"A", 3}]
      }

      c = %{
        itemized: by_schedule_line[{"C", 1}],
        unitemized: by_schedule_line[{"C", 2}],
        total: by_schedule_line[{"C", 3}]
      }

      # "Amounts are assumed to be zero in the absence of a SMRY record"
      # (cal_format_201.pdf) -- so a missing schedule's total is 0 for the
      # combined figure, not an unknown to silently drop from the sum.
      combined_total = Decimal.add(a.total || Decimal.new(0), c.total || Decimal.new(0))

      {filing_id, %{monetary: a, nonmonetary: c, combined_total: combined_total}}
    end)
  end

  defp ceil_div(a, b), do: div(a + b - 1, b)

  defp pdf_url(filing_id, amend_id) do
    :io_lib.format(@pdf_url_format, [to_string(filing_id), to_string(amend_id)])
    |> IO.iodata_to_binary()
  end
end
