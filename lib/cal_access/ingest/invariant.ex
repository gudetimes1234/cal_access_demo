defmodule CalAccess.Ingest.Invariant do
  @moduledoc """
  Runs after classification, before any final insert (D8). Checks that
  every staged row landed in exactly one known bucket and that the
  counts balance. Raises `Halt` with a full report on any gap — there
  is no catch-all bucket anywhere that would hide a mismatch.
  """

  alias CalAccess.Ingest.{Halt, Rules}
  alias CalAccess.Repo

  @doc """
  `rcpt_stage`/`cvr_stage` are the `%{read:, staged:, rejected_parse:, ...}`
  maps returned by `Stage.copy_file/3`. Returns the final counts map
  (matching `ingest_runs`' counter columns) on success.
  """
  def check!(run_id, rcpt_stage, cvr_stage) do
    check_staged_count!(run_id, :rcpt, "stg_rcpt", rcpt_stage.staged)
    check_staged_count!(run_id, :cvr, "stg_cvr", cvr_stage.staged)

    check_anti_join!(run_id, :rcpt, "stg_rcpt", "stg_rcpt_class")
    check_anti_join!(run_id, :cvr, "stg_cvr", "stg_cvr_class")

    {rcpt_counts, rcpt_flags} = rcpt_bucket_counts(run_id)
    cvr_counts = cvr_bucket_counts(run_id)

    check_no_bucket!(run_id)

    counts = build_counts(rcpt_stage, cvr_stage, rcpt_counts, rcpt_flags, cvr_counts)

    check_equations!(run_id, rcpt_stage, cvr_stage, counts)
    check_rejected_rows_total!(run_id, counts)

    counts
  end

  defp check_staged_count!(run_id, kind, table, expected) do
    %{rows: [[actual]]} =
      Repo.query!("SELECT count(*) FROM #{table} WHERE ingest_run_id = $1", [run_id])

    if actual != expected do
      raise Halt,
        report:
          "INGEST HALTED (run #{run_id}): #{table} staged count mismatch.\n" <>
            "  expected #{expected}, found #{actual}.\n" <>
            "  Not done: is_active unchanged; staging for run #{run_id} kept for inspection."
    end

    _ = kind
    :ok
  end

  defp check_anti_join!(run_id, kind, stg_table, class_table) do
    %{rows: [[missing]]} =
      Repo.query!(
        "SELECT count(*) FROM #{stg_table} s WHERE s.ingest_run_id = $1 " <>
          "AND NOT EXISTS (SELECT 1 FROM #{class_table} k WHERE k.stg_id = s.id)",
        [run_id]
      )

    if missing != 0 do
      raise Halt,
        report:
          "INGEST HALTED (run #{run_id}): #{missing} #{kind} staged rows have no classification row " <>
            "in #{class_table}.\n" <>
            "  Not done: is_active unchanged; staging for run #{run_id} kept for inspection."
    end

    :ok
  end

  defp rcpt_bucket_counts(run_id) do
    %{rows: rows} =
      Repo.query!(
        """
        SELECT bucket, count(*),
               count(*) FILTER (WHERE bucket='loaded' AND memo_code='0'),
               count(*) FILTER (WHERE unmatched_496_in_period),
               count(*) FILTER (WHERE possible_duplicate_496),
               count(*) FILTER (WHERE bucket='loaded' AND has_no_cover_page)
        FROM stg_rcpt_class WHERE ingest_run_id = $1 GROUP BY bucket
        """,
        [run_id],
        timeout: :infinity
      )

    by_bucket =
      Enum.into(rows, %{}, fn [bucket, count, _, _, _, _] -> {bucket, count} end)

    flags = %{
      memo_zero: Enum.reduce(rows, 0, fn [_, _, mz, _, _, _], acc -> acc + mz end),
      unmatched: Enum.reduce(rows, 0, fn [_, _, _, um, _, _], acc -> acc + um end),
      possdup: Enum.reduce(rows, 0, fn [_, _, _, _, pd, _], acc -> acc + pd end),
      nocover: Enum.reduce(rows, 0, fn [_, _, _, _, _, nc], acc -> acc + nc end)
    }

    {by_bucket, flags}
  end

  defp cvr_bucket_counts(run_id) do
    %{rows: rows} =
      Repo.query!(
        "SELECT bucket, count(*) FROM stg_cvr_class WHERE ingest_run_id = $1 GROUP BY bucket",
        [run_id],
        timeout: :infinity
      )

    Enum.into(rows, %{}, fn [bucket, count] -> {bucket, count} end)
  end

  defp build_counts(rcpt_stage, cvr_stage, rcpt_counts, flags, cvr_counts) do
    loaded = Map.get(rcpt_counts, "loaded", 0)
    out_of_cycle = Map.get(rcpt_counts, "out_of_cycle", 0)
    superseded_amendment = Map.get(rcpt_counts, "superseded_amendment", 0)
    superseded_memo_x = Map.get(rcpt_counts, "superseded_memo_x", 0)
    superseded_496_dup = Map.get(rcpt_counts, "superseded_496_dup", 0)
    excluded = Map.get(rcpt_counts, "excluded_form_type", 0)
    rejected_bucket = Map.get(rcpt_counts, "rejected", 0)

    cvr_loaded = Map.get(cvr_counts, "loaded", 0)
    cvr_not_needed = Map.get(cvr_counts, "not_needed", 0)
    cvr_superseded = Map.get(cvr_counts, "superseded", 0)

    %{
      rcpt_rows_read: rcpt_stage.read,
      rcpt_rows_loaded: loaded,
      rcpt_rows_out_of_cycle: out_of_cycle,
      rcpt_rows_superseded: superseded_amendment + superseded_memo_x + superseded_496_dup,
      rcpt_rows_excluded_form_type: excluded,
      rcpt_rows_rejected: rejected_bucket + rcpt_stage.rejected_parse,
      rcpt_memo_x_count: superseded_memo_x,
      rcpt_memo_zero_count: flags.memo_zero,
      rcpt_unmatched_496_in_period_count: flags.unmatched,
      rcpt_possible_duplicate_496_count: flags.possdup,
      rcpt_orphan_no_cover_count: flags.nocover,
      cvr_rows_read: cvr_stage.read,
      cvr_rows_loaded: cvr_loaded,
      cvr_rows_not_needed: cvr_not_needed,
      cvr_rows_superseded: cvr_superseded,
      cvr_rows_rejected: cvr_stage.rejected_parse
    }
  end

  defp check_no_bucket!(run_id) do
    known = Rules.rcpt_buckets()

    %{rows: [[no_bucket]]} =
      Repo.query!(
        "SELECT count(*) FROM stg_rcpt_class WHERE ingest_run_id = $1 " <>
          "AND (bucket IS NULL OR NOT (bucket = ANY($2::text[])))",
        [run_id, known]
      )

    if no_bucket != 0 do
      groups = no_bucket_groups(run_id, known)
      samples = no_bucket_samples(run_id, known)

      raise Halt,
        report: no_bucket_report(run_id, no_bucket, groups, samples)
    end

    :ok
  end

  defp no_bucket_groups(run_id, known) do
    %{rows: rows} =
      Repo.query!(
        """
        SELECT count(*), k.bucket, k.form_type, k.memo_code
        FROM stg_rcpt_class k
        WHERE k.ingest_run_id = $1 AND (k.bucket IS NULL OR NOT (k.bucket = ANY($2::text[])))
        GROUP BY k.bucket, k.form_type, k.memo_code
        ORDER BY count(*) DESC
        """,
        [run_id, known]
      )

    Enum.map(rows, fn [count, bucket, form_type, memo_code] ->
      cause =
        cond do
          bucket == "pending_496" ->
            "F496P3 row with no cover page at its winning amendment (filer unknown)"

          is_nil(bucket) and is_nil(form_type) ->
            "unknown form type (blank)"

          is_nil(bucket) ->
            "in-cycle form type with no counting rule"

          true ->
            "unexpected bucket"
        end

      {count, bucket, form_type, memo_code, cause}
    end)
  end

  defp no_bucket_samples(run_id, known) do
    %{rows: rows} =
      Repo.query!(
        """
        SELECT s.line_number, s.filing_id, s.amend_id, s.line_item, s.form_type, s.memo_code,
               s.rcpt_date, s.amount, s.ctrib_naml, s.ctrib_namf
        FROM stg_rcpt_class k JOIN stg_rcpt s ON s.id = k.stg_id
        WHERE k.ingest_run_id = $1 AND (k.bucket IS NULL OR NOT (k.bucket = ANY($2::text[])))
        ORDER BY s.line_number
        LIMIT 25
        """,
        [run_id, known]
      )

    rows
  end

  defp no_bucket_report(run_id, no_bucket, groups, samples) do
    group_lines =
      Enum.map(groups, fn {count, bucket, form_type, memo_code, cause} ->
        "    #{count}  (bucket=#{inspect(bucket)})  form_type=#{form_type || "-"}   " <>
          "memo_code=#{memo_code || "-"}   #{cause}"
      end)

    sample_lines =
      Enum.map(samples, fn row ->
        Enum.join(row, "  ")
      end)

    """
    INGEST HALTED (run #{run_id}): RCPT_CD.TSV rows with no bucket.
      #{no_bucket} rows with no bucket
      Rows with no bucket, grouped:
    #{Enum.join(group_lines, "\n")}
      First 25: line  FILING_ID  AMEND_ID  LINE_ITEM  FORM_TYPE  MEMO_CODE  RCPT_DATE  AMOUNT  CTRIB_NAML CTRIB_NAMF
    #{Enum.join(sample_lines, "\n")}
      Not done: is_active unchanged; staging for run #{run_id} kept for inspection.
    """
  end

  defp check_equations!(run_id, rcpt_stage, cvr_stage, counts) do
    rcpt_total =
      counts.rcpt_rows_loaded + counts.rcpt_rows_out_of_cycle + counts.rcpt_rows_superseded +
        counts.rcpt_rows_excluded_form_type + counts.rcpt_rows_rejected

    cvr_total =
      counts.cvr_rows_loaded + counts.cvr_rows_not_needed + counts.cvr_rows_superseded +
        counts.cvr_rows_rejected

    cond do
      rcpt_total != rcpt_stage.read ->
        raise Halt,
          report: unbalanced_report(run_id, "RCPT_CD.TSV", rcpt_stage.read, rcpt_total, run_id)

      cvr_total != cvr_stage.read ->
        raise Halt,
          report:
            unbalanced_report(
              run_id,
              "CVR_CAMPAIGN_DISCLOSURE_CD.TSV",
              cvr_stage.read,
              cvr_total,
              run_id
            )

      true ->
        :ok
    end
  end

  defp unbalanced_report(run_id, file, read, total, _run_id2) do
    diff = read - total

    """
    INGEST HALTED (run #{run_id}): #{file} row counts do not balance.
      read #{read}  vs  bucket total #{total}   (#{diff} rows unaccounted for)
      Not done: is_active unchanged; staging for run #{run_id} kept for inspection.
    """
  end

  defp check_rejected_rows_total!(run_id, counts) do
    check_rejected_total!(run_id, "RCPT_CD.TSV", counts.rcpt_rows_rejected)
    check_rejected_total!(run_id, "CVR_CAMPAIGN_DISCLOSURE_CD.TSV", counts.cvr_rows_rejected)
  end

  defp check_rejected_total!(run_id, source_file, expected) do
    %{rows: [[actual]]} =
      Repo.query!(
        "SELECT count(*) FROM rejected_rows WHERE ingest_run_id = $1 AND source_file = $2",
        [run_id, source_file]
      )

    if actual != expected do
      raise Halt,
        report:
          "INGEST HALTED (run #{run_id}): rejected_rows count for #{source_file} is #{actual}, " <>
            "expected #{expected}.\n" <>
            "  Not done: is_active unchanged; staging for run #{run_id} kept for inspection."
    end

    :ok
  end
end
