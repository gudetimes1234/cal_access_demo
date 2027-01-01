defmodule CalAccess.Ingest.Report do
  @moduledoc """
  Collects samples while staging still exists (possible_duplicate_496,
  orphan cover pages, unparseable F460 periods), then prints the final
  summary: per-file bucket breakdowns, the balance equations, flagged
  rows with samples, DB sizes, and the rerun comparison.
  """

  alias CalAccess.Repo

  @doc "Gathers sample data from staging. Call before `Stage.clear/1`."
  def collect(run_id, counts) do
    %{
      counts: counts,
      possible_duplicate_496_samples: possible_duplicate_496_samples(run_id),
      orphan_breakdown: orphan_breakdown(run_id),
      orphan_samples: orphan_samples(run_id),
      unparseable_f460_periods: unparseable_f460_periods(run_id)
    }
  end

  defp possible_duplicate_496_samples(run_id) do
    %{rows: rows} =
      Repo.query!(
        """
        SELECT k.stg_id, s.filing_id, s.line_number, k.filer_id, k.name_key, k.amount, k.rcpt_date,
               m.stg_id AS matched_stg_id
        FROM stg_rcpt_class k
        JOIN stg_rcpt s ON s.id = k.stg_id
        LEFT JOIN LATERAL (
          SELECT m.stg_id FROM stg_rcpt_class m
          WHERE m.ingest_run_id = $1 AND m.bucket = 'loaded' AND m.form_type IN ('A','C')
            AND m.filer_id = k.filer_id AND m.name_key = k.name_key
            AND m.amount = k.amount AND m.rcpt_date = k.rcpt_date
          LIMIT 1
        ) m ON true
        WHERE k.ingest_run_id = $1 AND k.possible_duplicate_496
        ORDER BY s.line_number
        LIMIT 10
        """,
        [run_id],
        timeout: :infinity
      )

    rows
  end

  defp orphan_breakdown(run_id) do
    %{rows: [[loaded_orphans, total_versions, no_cover_at_any, cover_at_other]]} =
      Repo.query!(
        """
        SELECT
          count(*) FILTER (WHERE bucket = 'loaded'),
          count(*),
          count(*) FILTER (WHERE NOT cover_at_other_amend),
          count(*) FILTER (WHERE cover_at_other_amend)
        FROM (
          SELECT k.filing_id, k.amend_id, k.bucket,
                 EXISTS (SELECT 1 FROM stg_cvr c WHERE c.ingest_run_id = $1 AND c.filing_id = k.filing_id)
                   AS cover_at_other_amend
          FROM stg_rcpt_class k
          WHERE k.ingest_run_id = $1 AND k.has_no_cover_page
            AND k.bucket IS DISTINCT FROM 'superseded_amendment'
          GROUP BY k.filing_id, k.amend_id, k.bucket
        ) versions
        """,
        [run_id],
        timeout: :infinity
      )

    %{
      loaded_orphans: loaded_orphans,
      total_orphan_versions: total_versions,
      no_cover_at_any_amendment: no_cover_at_any,
      cover_at_other_amendment: cover_at_other
    }
  end

  defp orphan_samples(run_id) do
    %{rows: versions} =
      Repo.query!(
        """
        SELECT k.filing_id, k.amend_id, count(*) AS winning_rows,
               count(*) FILTER (WHERE k.bucket = 'loaded') AS loaded_rows
        FROM stg_rcpt_class k
        WHERE k.ingest_run_id = $1 AND k.has_no_cover_page
          AND k.bucket IS DISTINCT FROM 'superseded_amendment'
        GROUP BY k.filing_id, k.amend_id
        ORDER BY loaded_rows DESC, k.filing_id
        LIMIT 10
        """,
        [run_id],
        timeout: :infinity
      )

    Enum.map(versions, fn [filing_id, amend_id, winning_rows, loaded_rows] ->
      %{rows: donor_rows} =
        Repo.query!(
          """
          SELECT s.line_number, s.ctrib_naml, k.rcpt_date, k.amount, k.bucket
          FROM stg_rcpt_class k JOIN stg_rcpt s ON s.id = k.stg_id
          WHERE k.ingest_run_id = $1 AND k.filing_id = $2 AND k.amend_id = $3
          ORDER BY s.line_number
          LIMIT 3
          """,
          [run_id, filing_id, amend_id],
          timeout: :infinity
        )

      %{
        filing_id: filing_id,
        amend_id: amend_id,
        winning_rows: winning_rows,
        loaded_rows: loaded_rows,
        donors: donor_rows
      }
    end)
  end

  defp unparseable_f460_periods(run_id) do
    %{rows: [[count]]} =
      Repo.query!(
        """
        SELECT count(*) FROM (
          SELECT DISTINCT ON (cv.filing_id) cv.filing_id
          FROM stg_cvr cv
          WHERE cv.ingest_run_id = $1 AND btrim(cv.form_type) = 'F460'
            AND (calaccess_parse_date(cv.from_date) IS NULL OR calaccess_parse_date(cv.thru_date) IS NULL)
          ORDER BY cv.filing_id, cv.amend_id::int DESC
        ) t
        """,
        [run_id],
        timeout: :infinity
      )

    count
  end

  @doc "Prints the full plain-text summary to stdout (or stderr, on halt, via the mix task)."
  def print(run, data, rerun) do
    IO.puts(format(run, data, rerun))
  end

  def format(run, data, rerun) do
    c = data.counts

    """
    ============================================================
    CalAccess ingest run #{run.id} (cycle #{run.source_cycle}) complete
    ============================================================

    RCPT_CD.TSV
      read                   #{c.rcpt_rows_read}
      loaded                 #{c.rcpt_rows_loaded}
      out_of_cycle           #{c.rcpt_rows_out_of_cycle}
      superseded             #{c.rcpt_rows_superseded}  (memo_x=#{c.rcpt_memo_x_count})
      excluded_form_type     #{c.rcpt_rows_excluded_form_type}
      rejected               #{c.rcpt_rows_rejected}
      -> balanced: #{c.rcpt_rows_read == c.rcpt_rows_loaded + c.rcpt_rows_out_of_cycle + c.rcpt_rows_superseded + c.rcpt_rows_excluded_form_type + c.rcpt_rows_rejected}

    CVR_CAMPAIGN_DISCLOSURE_CD.TSV
      read                   #{c.cvr_rows_read}
      loaded                 #{c.cvr_rows_loaded}
      not_needed             #{c.cvr_rows_not_needed}
      superseded             #{c.cvr_rows_superseded}
      rejected               #{c.cvr_rows_rejected}
      -> balanced: #{c.cvr_rows_read == c.cvr_rows_loaded + c.cvr_rows_not_needed + c.cvr_rows_superseded + c.cvr_rows_rejected}

    Flags
      memo_zero_count                 #{c.rcpt_memo_zero_count}
      unmatched_496_in_period_count   #{c.rcpt_unmatched_496_in_period_count}
      possible_duplicate_496_count    #{c.rcpt_possible_duplicate_496_count}  (kept out of the subtotal, flagged only)
    #{format_possible_duplicate_samples(data.possible_duplicate_496_samples)}

    Orphan cover pages (D6: no cover at the exact winning version)
      loaded orphan rows (rcpt_orphan_no_cover_count)   #{c.rcpt_orphan_no_cover_count}
      total winning versions with no cover               #{data.orphan_breakdown.total_orphan_versions}
        no cover at any amendment                         #{data.orphan_breakdown.no_cover_at_any_amendment}
        cover only at another amendment                    #{data.orphan_breakdown.cover_at_other_amendment}
    #{format_orphan_samples(data.orphan_samples)}

    F460 cover pages with unparseable periods: #{data.unparseable_f460_periods}

    Database size: #{db_size()}
    #{format_table_counts()}

    #{format_rerun(rerun, run)}
    """
  end

  defp format_possible_duplicate_samples([]), do: "  (no possible_duplicate_496 samples)"

  defp format_possible_duplicate_samples(samples) do
    Enum.map_join(samples, "\n", fn [
                                      stg_id,
                                      filing_id,
                                      line,
                                      filer_id,
                                      name_key,
                                      amount,
                                      date,
                                      matched
                                    ] ->
      "    stg_id=#{stg_id} filing_id=#{filing_id} line=#{line} filer_id=#{filer_id} " <>
        "name=#{name_key} amount=#{amount} date=#{date} matched_against_stg_id=#{matched}"
    end)
  end

  defp format_orphan_samples([]), do: "  (no orphan version samples)"

  defp format_orphan_samples(samples) do
    Enum.map_join(samples, "\n", fn s ->
      donors =
        Enum.map_join(s.donors, "; ", fn [line, name, date, amount, bucket] ->
          "line=#{line} #{name} #{date} #{amount} (#{bucket})"
        end)

      "    filing_id=#{s.filing_id} amend_id=#{s.amend_id} winning_rows=#{s.winning_rows} " <>
        "loaded_rows=#{s.loaded_rows} donors: #{donors}"
    end)
  end

  defp db_size do
    %{rows: [[size]]} = Repo.query!("SELECT pg_size_pretty(pg_database_size(current_database()))")
    size
  end

  defp format_table_counts do
    tables = ~w(filings contributions rejected_rows ingest_runs)

    Enum.map_join(tables, "\n", fn table ->
      %{rows: [[count]]} = Repo.query!("SELECT count(*) FROM #{table}")
      "  #{table}: #{count}"
    end)
  end

  defp format_rerun(nil, _run) do
    "Rerun comparison: no previous complete run with the same zip_sha256/cycle to compare."
  end

  defp format_rerun(prev, run) do
    cur = run

    loaded_match = cur.rcpt_rows_loaded == prev.rcpt_rows_loaded
    cvr_match = cur.cvr_rows_loaded == prev.cvr_rows_loaded

    sum_result =
      Repo.query!(
        "SELECT sum(amount) FROM contributions WHERE ingest_run_id = $1",
        [cur.id]
      )

    %{rows: [[cur_sum]]} = sum_result

    prev_sum_result =
      Repo.query!(
        "SELECT sum(amount) FROM contributions WHERE ingest_run_id = $1",
        [prev.id]
      )

    %{rows: [[prev_sum]]} = prev_sum_result

    sum_match = cur_sum == prev_sum and not is_nil(cur_sum)

    """
    Rerun comparison vs run #{prev.id}:
      rcpt_rows_loaded: #{cur.rcpt_rows_loaded} vs #{prev.rcpt_rows_loaded} -> #{if loaded_match, do: "MATCH", else: "DIFFERS"}
      SUM(amount):       #{cur_sum} vs #{prev_sum} -> #{if sum_match, do: "MATCH", else: "DIFFERS"}
      cvr_rows_loaded:   #{cur.cvr_rows_loaded} vs #{prev.cvr_rows_loaded} -> #{if cvr_match, do: "MATCH", else: "DIFFERS"}
    """
  end
end
