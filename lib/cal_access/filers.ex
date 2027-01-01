defmodule CalAccess.Filers do
  @moduledoc """
  Committee pages: one filer's itemized gifts received, plus the totals
  that filer itself reported on `SMRY_CD`, over the active ingest run only.

  Amendments: a filing's `filings` row already holds the winning
  `amend_id` (the same resolution `CalAccess.Search`/the ingest pipeline
  use) -- SMRY is joined on that exact `(filing_id, amend_id)`, never a
  separately-computed "latest SMRY" pair. Checked directly against the
  Parquet lake (filing 2827541: Schedule A Line 1/2 differ between
  amend_id 0 and 1 by $200 each way, but Line 3 -- the total -- is
  identical; amend_id tracks 1:1 with the cover page's own amendment, not
  some separate SMRY-only sequence).

  Itemized vs. reported totals, per Form 460 (`cal_format_201.pdf`,
  "Schedule A Summary" / form text): SMRY `FORM_TYPE='A'`, `LINE_ITEM`:
    1 = itemized monetary contributions this period
    2 = unitemized monetary contributions (<$100) this period
    3 = total monetary contributions this period (1 + 2)
  All three are "this period" only (`AMOUNT_A`); Schedule A's own summary
  carries no year-to-date column, so there's nothing to wrongly add across
  periods here. (`FORM_TYPE='F460'` LINE_ITEM 1 carries both `AMOUNT_A`
  this-period and `AMOUNT_B` cumulative-to-date for the same figure, but
  this module never reads that row, so the two are never at risk of being
  summed together.)

  Never: a page reading `SMRY_CD` numbers never gets called the
  committee's "total raised" -- it's the one number the committee itself
  reported, shown next to, not combined with, what this pipeline loaded.
  """

  alias CalAccess.Repo

  @gifts_per_page 50
  @filings_per_page 20

  @pdf_url_format "https://cal-access.sos.ca.gov/PDFGen/pdfgen.prg?filingid=~s&amendid=~s"

  @doc """
  Returns `{:ok, %{filer_id, name, gifts: ..., filings: ...}}` for the
  given `filer_id` over the active run, or `{:error, :no_active_run}` /
  `{:error, :not_found}`.

  `opts`: `:gifts_page` (default 1), `:filings_page` (default 1).
  """
  def committee(filer_id, opts \\ []) when is_binary(filer_id) do
    gifts_page = max(Keyword.get(opts, :gifts_page, 1), 1)
    filings_page = max(Keyword.get(opts, :filings_page, 1), 1)

    case active_run() do
      nil ->
        {:error, :no_active_run}

      %{id: run_id, zip_sha256: sha256} ->
        case committee_name(run_id, filer_id) do
          nil -> {:error, :not_found}
          name -> {:ok, build_committee(run_id, sha256, filer_id, name, gifts_page, filings_page)}
        end
    end
  end

  # Returns the active run's id AND the zip_sha256 that produced it, so
  # SMRY (read straight from the Parquet lake, not loaded into Postgres)
  # is always looked up against the exact same zip as the active run --
  # never a separately-tracked "current" lake directory that could drift.
  defp active_run do
    case Repo.query!("SELECT id, zip_sha256 FROM ingest_runs WHERE is_active LIMIT 1", []) do
      %{rows: [[id, sha256]]} -> %{id: id, zip_sha256: sha256}
      %{rows: []} -> nil
    end
  end

  defp committee_name(run_id, filer_id) do
    sql = """
    SELECT filer_naml FROM filings
    WHERE ingest_run_id = $1 AND filer_id = $2 AND filer_naml IS NOT NULL
    ORDER BY rpt_date DESC NULLS LAST
    LIMIT 1
    """

    case Repo.query!(sql, [run_id, filer_id]) do
      %{rows: [[name]]} -> name
      %{rows: []} -> nil
    end
  end

  defp build_committee(run_id, sha256, filer_id, name, gifts_page, filings_page) do
    %{
      filer_id: filer_id,
      name: name,
      gifts: fetch_gifts_page(run_id, filer_id, gifts_page),
      filings: fetch_filings_page(run_id, sha256, filer_id, filings_page)
    }
  end

  # ===================== Itemized gifts =====================
  # Paginated query plus a SEPARATE aggregate query for the total -- the
  # database sums every clean gift, not just the page we loaded, so a
  # committee with 121,000+ gifts (ActBlue California, the largest in this
  # run) never has all of them pulled into the app at once.

  defp fetch_gifts_page(run_id, filer_id, page) do
    offset = (page - 1) * @gifts_per_page

    clean_total = clean_total_sum(run_id, filer_id)
    total_count = gift_count(run_id, filer_id, flagged: false)
    flagged_count = gift_count(run_id, filer_id, flagged: true)

    rows_sql = """
    SELECT c.amount, c.rcpt_date, c.ctrib_naml, c.ctrib_namf, c.filing_id, c.amend_id,
           c.unmatched_496_in_period, c.possible_duplicate_496
    FROM contributions c
    JOIN filings f ON f.ingest_run_id = c.ingest_run_id AND f.filing_id = c.filing_id
    WHERE c.ingest_run_id = $1 AND f.filer_id = $2
    ORDER BY c.rcpt_date DESC, c.id DESC
    LIMIT $3 OFFSET $4
    """

    %{rows: rows} = Repo.query!(rows_sql, [run_id, filer_id, @gifts_per_page, offset])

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

  defp row_to_gift([amount, rcpt_date, naml, namf, filing_id, amend_id, unmatched?, dup?]) do
    flag_label =
      cond do
        unmatched? -> "unmatched 496"
        dup? -> "possible duplicate 496"
        true -> nil
      end

    %{
      amount: amount,
      rcpt_date: rcpt_date,
      donor: [namf, naml] |> Enum.reject(&(&1 in [nil, ""])) |> Enum.join(" "),
      filing_id: filing_id,
      amend_id: amend_id,
      flag_label: flag_label,
      pdf_url: pdf_url(filing_id, amend_id)
    }
  end

  defp clean_total_sum(run_id, filer_id) do
    sql = """
    SELECT coalesce(sum(c.amount), 0)
    FROM contributions c
    JOIN filings f ON f.ingest_run_id = c.ingest_run_id AND f.filing_id = c.filing_id
    WHERE c.ingest_run_id = $1 AND f.filer_id = $2
      AND NOT c.unmatched_496_in_period AND NOT c.possible_duplicate_496
    """

    %{rows: [[total]]} = Repo.query!(sql, [run_id, filer_id])
    total
  end

  defp gift_count(run_id, filer_id, flagged: flagged?) do
    flag_sql =
      if flagged?,
        do: "(c.unmatched_496_in_period OR c.possible_duplicate_496)",
        else: "NOT (c.unmatched_496_in_period OR c.possible_duplicate_496)"

    sql = """
    SELECT count(*)
    FROM contributions c
    JOIN filings f ON f.ingest_run_id = c.ingest_run_id AND f.filing_id = c.filing_id
    WHERE c.ingest_run_id = $1 AND f.filer_id = $2 AND #{flag_sql}
    """

    %{rows: [[count]]} = Repo.query!(sql, [run_id, filer_id])
    count
  end

  # ===================== Filings + their reported SMRY totals =====================

  defp fetch_filings_page(run_id, sha256, filer_id, page) do
    offset = (page - 1) * @filings_per_page

    count_sql = "SELECT count(*) FROM filings WHERE ingest_run_id = $1 AND filer_id = $2"
    %{rows: [[total_count]]} = Repo.query!(count_sql, [run_id, filer_id])

    rows_sql = """
    SELECT filing_id, amend_id, form_type, rpt_date, from_date, thru_date
    FROM filings
    WHERE ingest_run_id = $1 AND filer_id = $2
    ORDER BY rpt_date DESC NULLS LAST, filing_id DESC
    LIMIT $3 OFFSET $4
    """

    %{rows: rows} = Repo.query!(rows_sql, [run_id, filer_id, @filings_per_page, offset])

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

    smry_by_filing = fetch_smry_totals_batch(sha256, page_filings)

    filings =
      Enum.map(page_filings, fn f -> Map.put(f, :smry, Map.get(smry_by_filing, f.filing_id)) end)

    %{
      page: page,
      per_page: @filings_per_page,
      total_pages: max(ceil_div(total_count, @filings_per_page), 1),
      rows: filings
    }
  end

  # SMRY is read straight from the Parquet lake (not loaded into Postgres
  # -- it's not part of the counting-rule pipeline, just reference data
  # for this one page), joined on each filing's OWN winning (filing_id,
  # amend_id), never a separately-resolved "latest SMRY" amendment, and
  # always from the SAME zip (by checksum) that produced the active run.
  # One DuckDB query for the whole page, not one process per filing.
  defp fetch_smry_totals_batch(_sha256, []), do: %{}

  defp fetch_smry_totals_batch(sha256, page_filings) do
    lake_base = Application.get_env(:cal_access, :parquet_lake_base_dir, "tmp/parquet-lake")
    smry_path = Path.join([lake_base, sha256 || "", "smry_cd.parquet"])

    if sha256 && File.exists?(smry_path) do
      values =
        Enum.map_join(page_filings, ", ", fn f ->
          "(#{duckdb_quote(f.filing_id)}, #{f.amend_id})"
        end)

      # Schedule A (monetary) AND Schedule C (nonmonetary) -- RCPT_CD's
      # own classify step already loads both as gifts (classify.ex:
      # `WHEN r.form_type IN ('A', 'C') THEN 'loaded'`), so showing only
      # Schedule A here would make the reported numbers disagree with our
      # own itemized total for any filing with in-kind (nonmonetary)
      # gifts. Checked against filing 2827541/amend 1 (hand-verified
      # against its PDF): Schedule A $4,303.67/$1,292.24/$5,595.91 +
      # Schedule C $4,897.00/$0.00/$4,897.00 -- both present here exactly.
      sql = """
      SELECT FILING_ID, trim(FORM_TYPE), LINE_ITEM, try_cast(AMOUNT_A AS DECIMAL(18,2))
      FROM read_parquet(#{duckdb_quote(smry_path)})
      WHERE (FILING_ID, try_cast(AMEND_ID AS INTEGER)) IN (#{values})
        AND trim(FORM_TYPE) IN ('A', 'C') AND LINE_ITEM IN ('1', '2', '3')
      """

      case System.cmd("duckdb", ["-no-agent", "-csv", "-noheader", "-c", sql],
             stderr_to_stdout: true
           ) do
        {out, 0} -> parse_smry_csv(out)
        {_out, _status} -> %{}
      end
    else
      %{}
    end
  end

  defp parse_smry_csv(out) do
    out
    |> String.split("\n", trim: true)
    |> Enum.map(fn line -> String.split(line, ",") end)
    |> Enum.group_by(fn [filing_id, _schedule, _line, _amt] -> filing_id end)
    |> Map.new(fn {filing_id, rows} ->
      by_schedule_line =
        Map.new(rows, fn [_filing_id, schedule, line, amt] ->
          {{schedule, line}, parse_decimal(amt)}
        end)

      a = %{
        itemized: by_schedule_line[{"A", "1"}],
        unitemized: by_schedule_line[{"A", "2"}],
        total: by_schedule_line[{"A", "3"}]
      }

      c = %{
        itemized: by_schedule_line[{"C", "1"}],
        unitemized: by_schedule_line[{"C", "2"}],
        total: by_schedule_line[{"C", "3"}]
      }

      # "Amounts are assumed to be zero in the absence of a SMRY record"
      # (cal_format_201.pdf) -- so a missing schedule's total is 0 for the
      # combined figure, not an unknown to silently drop from the sum.
      combined_total = Decimal.add(a.total || Decimal.new(0), c.total || Decimal.new(0))

      {filing_id, %{monetary: a, nonmonetary: c, combined_total: combined_total}}
    end)
  end

  defp parse_decimal(s) do
    case Decimal.parse(s) do
      {d, _} -> d
      :error -> nil
    end
  end

  defp duckdb_quote(value), do: "'" <> String.replace(value, "'", "''") <> "'"

  defp ceil_div(a, b), do: div(a + b - 1, b)

  defp pdf_url(filing_id, amend_id) do
    :io_lib.format(@pdf_url_format, [to_string(filing_id), to_string(amend_id)])
    |> IO.iodata_to_binary()
  end
end
