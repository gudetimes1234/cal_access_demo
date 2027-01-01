defmodule CalAccess.Ingest.Classify do
  @moduledoc """
  Amendment resolution and bucket classification (design doc §5):
  pre-check for duplicate cover rows, statement A (winner/cover/base
  bucket for every staged RCPT row), statements B1/B2 (F496P3 period
  coverage and A/C match, decided in `Rules`, written back), statement
  C (CVR buckets), and classification-time rejects into
  `rejected_rows`.
  """

  alias CalAccess.Ingest.{Halt, Rules}
  alias CalAccess.Repo

  def run(run_id, {from_date, to_date}) do
    {:ok, _} =
      Repo.transact(
        fn ->
          Repo.query!("SET LOCAL work_mem = '256MB'", [], log: false)

          precheck_duplicate_cover!(run_id)
          statement_a!(run_id, from_date, to_date)
          facts = statement_b1(run_id)

          decisions =
            Enum.map(facts, fn {stg_id, covered, matched} ->
              {stg_id, Rules.classify_496(covered, matched)}
            end)

          statement_b2!(run_id, decisions)
          statement_c!(run_id)
          insert_classification_rejects!(run_id)

          {:ok, :classified}
        end,
        timeout: :infinity
      )

    :ok
  end

  defp precheck_duplicate_cover!(run_id) do
    %{rows: rows} =
      Repo.query!(
        """
        SELECT filing_id, amend_id, count(*)
        FROM stg_cvr
        WHERE ingest_run_id = $1::bigint
        GROUP BY 1, 2
        HAVING count(*) > 1
        """,
        [run_id],
        log: false,
        timeout: :infinity
      )

    unless rows == [] do
      lines =
        Enum.map(rows, fn [filing_id, amend_id, count] ->
          "  filing_id=#{filing_id} amend_id=#{amend_id} appears #{count} times"
        end)

      raise Halt,
        report:
          "INGEST HALTED (run #{run_id}): duplicate (filing_id, amend_id) cover rows in stg_cvr.\n" <>
            Enum.join(lines, "\n") <>
            "\n  Not done: is_active unchanged; staging for run #{run_id} kept for inspection."
    end
  end

  defp statement_a!(run_id, from_date, to_date) do
    sql = ~S"""
    INSERT INTO stg_rcpt_class (ingest_run_id, stg_id, filing_id, amend_id, form_type, memo_code, filer_id,
                                rcpt_date, amount, name_key, bucket, reject_column, reject_reason, has_no_cover_page)
    WITH r AS (
      SELECT s.id, s.filing_id, s.amend_id::int AS amend_id,
             NULLIF(btrim(s.form_type),'') AS form_type, NULLIF(btrim(s.memo_code),'') AS memo_code,
             calaccess_parse_date(s.rcpt_date) AS rcpt_date, calaccess_parse_amount(s.amount) AS amount,
             lower(btrim(coalesce(s.ctrib_naml,''))) || '|' || lower(btrim(coalesce(s.ctrib_namf,''))) AS name_key
      FROM stg_rcpt s WHERE s.ingest_run_id = $1::bigint
    ),
    winner AS (
      SELECT filing_id, max(amend_id) AS amend_id FROM r GROUP BY filing_id
    ),
    cover AS (
      SELECT c.filing_id, c.amend_id::int AS amend_id, NULLIF(btrim(c.filer_id),'') AS filer_id
      FROM stg_cvr c WHERE c.ingest_run_id = $1::bigint
    ),
    x AS (
      SELECT r.*, w.amend_id AS winning_amend_id, cv.filer_id,
             (cv.filing_id IS NULL) AS has_no_cover_page
      FROM r JOIN winner w ON w.filing_id = r.filing_id
      LEFT JOIN cover cv ON cv.filing_id = w.filing_id AND cv.amend_id = w.amend_id
    ),
    y AS (
      SELECT x.*,
        CASE
          WHEN x.amend_id <> x.winning_amend_id               THEN 'superseded_amendment'
          WHEN x.rcpt_date IS NULL                            THEN 'rejected'
          WHEN x.rcpt_date NOT BETWEEN $2::date AND $3::date  THEN 'out_of_cycle'
          WHEN x.form_type IN ('I','F401A')                   THEN 'excluded_form_type'
          WHEN x.memo_code = 'X'                              THEN 'superseded_memo_x'
          WHEN x.memo_code IS NOT NULL AND x.memo_code <> '0' THEN NULL
          WHEN x.amount IS NULL                               THEN 'rejected'
          WHEN x.form_type IN ('A','C')                       THEN 'loaded'
          WHEN x.form_type = 'F496P3'                         THEN 'pending_496'
        END AS bucket
      FROM x
    )
    SELECT $1::bigint, y.id, y.filing_id, y.amend_id, y.form_type, y.memo_code, y.filer_id, y.rcpt_date, y.amount,
           CASE WHEN y.bucket IN ('loaded','pending_496') THEN y.name_key END,
           y.bucket,
           CASE WHEN y.bucket='rejected' THEN CASE WHEN y.rcpt_date IS NULL THEN 'RCPT_DATE' ELSE 'AMOUNT' END END,
           CASE WHEN y.bucket='rejected' THEN CASE WHEN y.rcpt_date IS NULL
                THEN 'RCPT_DATE blank or not M/D/YYYY' ELSE 'AMOUNT blank or not a number' END END,
           y.has_no_cover_page
    FROM y;
    """

    Repo.query!(sql, [run_id, from_date, to_date], log: false, timeout: :infinity)
  end

  defp statement_b1(run_id) do
    sql = ~S"""
    WITH c AS (
      SELECT stg_id, filer_id, name_key, amount, rcpt_date FROM stg_rcpt_class
      WHERE ingest_run_id = $1::bigint AND bucket = 'pending_496' AND filer_id IS NOT NULL
    ),
    periods AS (
      SELECT DISTINCT ON (cv.filing_id)
             NULLIF(btrim(cv.filer_id),'') AS filer_id,
             calaccess_parse_date(cv.from_date) AS from_date, calaccess_parse_date(cv.thru_date) AS thru_date
      FROM stg_cvr cv
      WHERE cv.ingest_run_id = $1::bigint AND btrim(cv.form_type) = 'F460'
      ORDER BY cv.filing_id, cv.amend_id::int DESC
    ),
    covered AS (
      SELECT DISTINCT c.stg_id FROM c JOIN periods p ON p.filer_id = c.filer_id
      WHERE p.from_date IS NOT NULL AND p.thru_date IS NOT NULL
        AND c.rcpt_date BETWEEN p.from_date AND p.thru_date
    ),
    matched AS (
      SELECT DISTINCT c.stg_id FROM c JOIN stg_rcpt_class m
        ON m.ingest_run_id = $1::bigint AND m.bucket = 'loaded' AND m.form_type IN ('A','C')
       AND m.filer_id = c.filer_id AND m.name_key = c.name_key
       AND m.amount = c.amount AND m.rcpt_date = c.rcpt_date
    )
    SELECT c.stg_id, (cov.stg_id IS NOT NULL) AS covered, (mat.stg_id IS NOT NULL) AS matched
    FROM c LEFT JOIN covered cov USING (stg_id) LEFT JOIN matched mat USING (stg_id);
    """

    %{rows: rows} = Repo.query!(sql, [run_id], log: false, timeout: :infinity)
    Enum.map(rows, fn [stg_id, covered, matched] -> {stg_id, covered, matched} end)
  end

  defp statement_b2!(_run_id, []), do: :ok

  defp statement_b2!(run_id, decisions) do
    stg_ids = Enum.map(decisions, fn {stg_id, _} -> stg_id end)
    buckets = Enum.map(decisions, fn {_, d} -> d.bucket end)
    unmatched = Enum.map(decisions, fn {_, d} -> d.unmatched_496_in_period end)
    possdup = Enum.map(decisions, fn {_, d} -> d.possible_duplicate_496 end)

    sql = ~S"""
    UPDATE stg_rcpt_class k
    SET bucket = u.bucket, unmatched_496_in_period = u.unmatched, possible_duplicate_496 = u.possdup
    FROM unnest($2::bigint[], $3::text[], $4::boolean[], $5::boolean[]) AS u(stg_id, bucket, unmatched, possdup)
    WHERE k.ingest_run_id = $1::bigint AND k.stg_id = u.stg_id;
    """

    %{num_rows: num_rows} =
      Repo.query!(sql, [run_id, stg_ids, buckets, unmatched, possdup],
        log: false,
        timeout: :infinity
      )

    if num_rows != length(decisions) do
      raise Halt,
        report:
          "INGEST HALTED (run #{run_id}): F496P3 bucket writeback updated #{num_rows} rows, " <>
            "expected #{length(decisions)}.\n" <>
            "  Not done: is_active unchanged; staging for run #{run_id} kept for inspection."
    end

    :ok
  end

  defp statement_c!(run_id) do
    sql = ~S"""
    INSERT INTO stg_cvr_class (ingest_run_id, stg_id, filing_id, amend_id, bucket)
    WITH winners AS (SELECT filing_id, max(amend_id) AS amend_id FROM stg_rcpt_class
                     WHERE ingest_run_id = $1::bigint GROUP BY filing_id),
         loaded_versions AS (SELECT DISTINCT filing_id, amend_id FROM stg_rcpt_class
                             WHERE ingest_run_id = $1::bigint AND bucket = 'loaded')
    SELECT $1::bigint, c.id, c.filing_id, c.amend_id::int,
      CASE
        WHEN w.filing_id IS NULL           THEN 'not_needed'
        WHEN c.amend_id::int <> w.amend_id THEN 'superseded'
        WHEN lv.filing_id IS NOT NULL      THEN 'loaded'
        WHEN lv.filing_id IS NULL          THEN 'not_needed'
      END
    FROM stg_cvr c
    LEFT JOIN winners w ON w.filing_id = c.filing_id
    LEFT JOIN loaded_versions lv ON lv.filing_id = c.filing_id AND lv.amend_id = c.amend_id::int
    WHERE c.ingest_run_id = $1::bigint;
    """

    Repo.query!(sql, [run_id], log: false, timeout: :infinity)
  end

  defp insert_classification_rejects!(run_id) do
    sql = ~S"""
    INSERT INTO rejected_rows (ingest_run_id, source_file, line_number, column_name, reason)
    SELECT $1, 'RCPT_CD.TSV', s.line_number, k.reject_column, k.reject_reason
    FROM stg_rcpt_class k JOIN stg_rcpt s ON s.id = k.stg_id
    WHERE k.ingest_run_id = $1 AND k.bucket = 'rejected'
    """

    Repo.query!(sql, [run_id], log: false, timeout: :infinity)
  end
end
