defmodule CalAccess.Ingest.Load do
  @moduledoc """
  Collision pre-check, the `filings`/`contributions` INSERT…SELECT, and
  a row-count check after insert. Runs after `Invariant.check!/3` (D8),
  so nothing here needs to re-derive the bucket totals.
  """

  alias CalAccess.Ingest.Halt
  alias CalAccess.Repo

  def run(run_id) do
    precheck_collisions!(run_id)

    orphan_count = orphan_version_count(run_id)

    try do
      {:ok, _} =
        Repo.transact(
          fn ->
            filings_inserted = insert_filings!(run_id)
            contributions_inserted = insert_contributions!(run_id)

            %{rows: [[cvr_loaded]]} =
              Repo.query!(
                "SELECT count(*) FROM stg_cvr_class WHERE ingest_run_id = $1 AND bucket = 'loaded'",
                [run_id]
              )

            %{rows: [[rcpt_loaded]]} =
              Repo.query!(
                "SELECT count(*) FROM stg_rcpt_class WHERE ingest_run_id = $1 AND bucket = 'loaded'",
                [run_id]
              )

            expected_filings = cvr_loaded + orphan_count

            cond do
              filings_inserted != expected_filings ->
                raise Halt,
                  report:
                    "INGEST HALTED (run #{run_id}): inserted #{filings_inserted} filings rows, " <>
                      "expected #{expected_filings} (#{cvr_loaded} cover rows + #{orphan_count} orphan versions).\n" <>
                      "  Not done: is_active unchanged; staging for run #{run_id} kept for inspection."

              contributions_inserted != rcpt_loaded ->
                raise Halt,
                  report:
                    "INGEST HALTED (run #{run_id}): inserted #{contributions_inserted} contributions rows, " <>
                      "expected #{rcpt_loaded} loaded receipt rows.\n" <>
                      "  Not done: is_active unchanged; staging for run #{run_id} kept for inspection."

              true ->
                {:ok, :loaded}
            end
          end,
          timeout: :infinity
        )
    rescue
      e in Postgrex.Error ->
        case e do
          %Postgrex.Error{postgres: %{code: :unique_violation, detail: detail}} ->
            raise Halt,
              report:
                "INGEST HALTED (run #{run_id}): unique constraint violation while loading.\n" <>
                  "  #{detail}\n" <>
                  "  Not done: is_active unchanged; staging for run #{run_id} kept for inspection."

          other ->
            reraise other, __STACKTRACE__
        end
    end

    :ok
  end

  defp precheck_collisions!(run_id) do
    %{rows: rows} =
      Repo.query!(
        """
        SELECT k.filing_id, k.amend_id, k.form_type, btrim(s.line_item), array_agg(k.stg_id)
        FROM stg_rcpt_class k JOIN stg_rcpt s ON s.id = k.stg_id
        WHERE k.ingest_run_id = $1 AND k.bucket = 'loaded'
        GROUP BY 1, 2, 3, 4
        HAVING count(*) > 1
        """,
        [run_id],
        timeout: :infinity
      )

    unless rows == [] do
      stg_ids = Enum.flat_map(rows, fn [_, _, _, _, ids] -> ids end)

      %{rows: detail_rows, columns: columns} =
        Repo.query!("SELECT * FROM stg_rcpt WHERE id = ANY($1)", [stg_ids])

      lines =
        Enum.map(rows, fn [filing_id, amend_id, form_type, line_item, ids] ->
          "  filing_id=#{filing_id} amend_id=#{amend_id} form_type=#{form_type} line_item=#{line_item} stg_ids=#{inspect(ids)}"
        end)

      detail_lines =
        Enum.map(detail_rows, fn row ->
          columns
          |> Enum.zip(row)
          |> Enum.map_join(" ", fn {col, val} -> "#{col}=#{inspect(val)}" end)
        end)

      raise Halt,
        report:
          "INGEST HALTED (run #{run_id}): collision in loaded rows " <>
            "((filing_id, amend_id, form_type, line_item) is not unique).\n" <>
            Enum.join(lines, "\n") <>
            "\n  Full rows:\n  " <>
            Enum.join(detail_lines, "\n  ") <>
            "\n  Not done: is_active unchanged; staging for run #{run_id} kept for inspection."
    end

    :ok
  end

  defp orphan_version_count(run_id) do
    %{rows: [[count]]} =
      Repo.query!(
        "SELECT count(*) FROM (SELECT DISTINCT filing_id, amend_id FROM stg_rcpt_class " <>
          "WHERE ingest_run_id = $1 AND bucket = 'loaded' AND has_no_cover_page) t",
        [run_id]
      )

    count
  end

  defp insert_filings!(run_id) do
    sql = ~S"""
    INSERT INTO filings (ingest_run_id, filing_id, amend_id, filer_id, filer_naml, form_type,
                          rpt_date, from_date, thru_date, elect_date)
    WITH cover_loaded AS (
      SELECT $1::bigint AS ingest_run_id, cc.filing_id, cc.amend_id AS amend_id,
             NULLIF(btrim(cv.filer_id),'') AS filer_id, NULLIF(btrim(cv.filer_naml),'') AS filer_naml,
             NULLIF(btrim(cv.form_type),'') AS form_type,
             calaccess_parse_date(cv.rpt_date) AS rpt_date,
             calaccess_parse_date(cv.from_date) AS from_date,
             calaccess_parse_date(cv.thru_date) AS thru_date,
             calaccess_parse_date(cv.elect_date) AS elect_date
      FROM stg_cvr_class cc JOIN stg_cvr cv ON cv.id = cc.stg_id
      WHERE cc.ingest_run_id = $1::bigint AND cc.bucket = 'loaded'
    ),
    orphan AS (
      SELECT DISTINCT $1::bigint AS ingest_run_id, k.filing_id, k.amend_id,
             NULL::text AS filer_id, NULL::text AS filer_naml, NULL::text AS form_type,
             NULL::date AS rpt_date, NULL::date AS from_date, NULL::date AS thru_date, NULL::date AS elect_date
      FROM stg_rcpt_class k
      WHERE k.ingest_run_id = $1::bigint AND k.bucket = 'loaded' AND k.has_no_cover_page
    )
    SELECT * FROM cover_loaded
    UNION ALL
    SELECT * FROM orphan
    """

    %{num_rows: num_rows} = Repo.query!(sql, [run_id], timeout: :infinity)
    num_rows
  end

  defp insert_contributions!(run_id) do
    sql = ~S"""
    INSERT INTO contributions (ingest_run_id, filing_id, amend_id, line_item, tran_id,
                                ctrib_naml, ctrib_namf, ctrib_city, ctrib_st, ctrib_emp, ctrib_occ,
                                form_type, memo_code, tran_type, entity_cd, rcpt_date, amount,
                                unmatched_496_in_period, possible_duplicate_496, has_no_cover_page)
    SELECT $1::bigint, k.filing_id, k.amend_id, btrim(s.line_item), s.tran_id,
           s.ctrib_naml, s.ctrib_namf, s.ctrib_city, s.ctrib_st, s.ctrib_emp, s.ctrib_occ,
           k.form_type, k.memo_code, NULLIF(btrim(s.tran_type),''), NULLIF(btrim(s.entity_cd),''),
           k.rcpt_date, k.amount,
           k.unmatched_496_in_period, k.possible_duplicate_496, k.has_no_cover_page
    FROM stg_rcpt_class k JOIN stg_rcpt s ON s.id = k.stg_id
    WHERE k.ingest_run_id = $1::bigint AND k.bucket = 'loaded'
    """

    %{num_rows: num_rows} = Repo.query!(sql, [run_id], timeout: :infinity)
    num_rows
  end
end
