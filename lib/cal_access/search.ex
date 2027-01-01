defmodule CalAccess.Search do
  @moduledoc """
  Donor search over the active ingest run only.

  Matching rules:
    * every whitespace-separated token in the query must match somewhere in
      either the contributor's first or last name (so "frank nelson",
      "nelson frank" and "nelson" all find the same donor)
    * matching is case-insensitive substring matching via `ILIKE`
    * only rows belonging to the single active `ingest_runs` row are ever
      considered

  Donors are grouped by `(ctrib_naml, ctrib_namf, ctrib_city, ctrib_emp)`.
  When the same `(ctrib_naml, ctrib_namf)` shows up under more than one
  `(city, employer)` pair, every group under that name is flagged
  `ambiguous?: true` ("same name, may be different people") since we cannot
  tell whether it is actually the same donor.

  Flagged Form 496 gifts (`unmatched_496_in_period` or
  `possible_duplicate_496`) are always returned separately from clean gifts
  and are never included in `clean_total` or any other computed total.
  """

  alias CalAccess.Repo

  @min_query_length 3
  @group_limit 50
  @gifts_per_group_limit 500

  @pdf_url_format "https://cal-access.sos.ca.gov/PDFGen/pdfgen.prg?filingid=~s&amendid=~s"

  @doc """
  Searches donors by name across the active ingest run.

  Returns:
    * `{:ok, %{groups: [group], truncated: boolean}}`
    * `{:error, :too_short}` if fewer than #{@min_query_length} characters
      were typed (after trimming)
    * `{:error, :no_active_run}` if there is no active ingest run
  """
  def search(query_string) when is_binary(query_string) do
    trimmed = String.trim(query_string)

    cond do
      String.length(trimmed) < @min_query_length ->
        {:error, :too_short}

      true ->
        tokens =
          trimmed
          |> String.split(~r/\s+/)
          |> Enum.map(&String.downcase/1)
          |> Enum.reject(&(&1 == ""))

        case active_run_id() do
          nil -> {:error, :no_active_run}
          run_id -> {:ok, do_search(run_id, tokens)}
        end
    end
  end

  defp active_run_id do
    case Repo.query!("SELECT id FROM ingest_runs WHERE is_active LIMIT 1", []) do
      %{rows: [[id]]} -> id
      %{rows: []} -> nil
    end
  end

  defp do_search(run_id, tokens) do
    {groups, truncated} = fetch_groups(run_id, tokens)
    groups = mark_ambiguous(groups)
    groups = Enum.map(groups, &attach_gifts(&1, run_id))

    %{groups: groups, truncated: truncated}
  end

  defp fetch_groups(run_id, tokens) do
    {token_sql, token_params} =
      tokens
      |> Enum.with_index(2)
      |> Enum.map(fn {_token, idx} ->
        "(lower(ctrib_naml) ILIKE '%' || $#{idx} || '%' OR lower(ctrib_namf) ILIKE '%' || $#{idx} || '%')"
      end)
      |> then(fn clauses -> {Enum.join(clauses, " AND "), tokens} end)

    # MATERIALIZED keeps the planner from walking the (naml, namf) btree to
    # satisfy ORDER BY + LIMIT; the trigram GIN indexes get used instead
    # (measured on "smith": 1368 ms -> 46 ms).
    sql = """
    WITH g AS MATERIALIZED (
      SELECT ctrib_naml, ctrib_namf, ctrib_city, ctrib_emp
      FROM contributions
      WHERE ingest_run_id = $1
        AND #{token_sql}
      GROUP BY 1, 2, 3, 4
    )
    SELECT * FROM g
    ORDER BY lower(ctrib_naml) COLLATE "C", lower(ctrib_namf) COLLATE "C",
             lower(ctrib_city) COLLATE "C", lower(ctrib_emp) COLLATE "C",
             ctrib_naml COLLATE "C", ctrib_namf COLLATE "C", ctrib_city COLLATE "C", ctrib_emp COLLATE "C"
    LIMIT #{@group_limit + 1}
    """

    %{rows: rows} = Repo.query!(sql, [run_id | token_params])

    groups =
      Enum.map(rows, fn [naml, namf, city, emp] ->
        %{naml: naml, namf: namf, city: city, employer: emp}
      end)

    if length(groups) > @group_limit do
      {Enum.take(groups, @group_limit), true}
    else
      {groups, false}
    end
  end

  defp mark_ambiguous(groups) do
    pairs_per_name =
      groups
      |> Enum.group_by(fn g -> {g.naml, g.namf} end, fn g -> {g.city, g.employer} end)
      |> Map.new(fn {name, pairs} -> {name, Enum.uniq(pairs)} end)

    Enum.map(groups, fn g ->
      ambiguous? = length(Map.fetch!(pairs_per_name, {g.naml, g.namf})) > 1
      Map.put(g, :ambiguous?, ambiguous?)
    end)
  end

  defp attach_gifts(group, run_id) do
    gifts = fetch_gifts(run_id, group)
    {clean, flagged} = Enum.split_with(gifts, &(&1.flag_label == nil))

    clean_total =
      Enum.reduce(clean, Decimal.new(0), fn gift, acc -> Decimal.add(acc, gift.amount) end)

    group
    |> Map.put(:clean_total, clean_total)
    |> Map.put(:clean_gifts, clean)
    |> Map.put(:flagged_gifts, flagged)
  end

  defp fetch_gifts(run_id, %{naml: naml, namf: namf, city: city, employer: emp}) do
    # `IS NOT DISTINCT FROM` defeats the (ctrib_naml, ctrib_namf) btree index
    # (measured: 128 ms seq scan vs 1.3 ms index scan), so build `col = $n`
    # or `col IS NULL` per column instead.
    {where, params} =
      [
        {"c.ctrib_naml", naml},
        {"c.ctrib_namf", namf},
        {"c.ctrib_city", city},
        {"c.ctrib_emp", emp}
      ]
      |> Enum.reduce({[], [run_id]}, fn
        {col, nil}, {clauses, params} ->
          {["#{col} IS NULL" | clauses], params}

        {col, val}, {clauses, params} ->
          {["#{col} = $#{length(params) + 1}" | clauses], params ++ [val]}
      end)

    sql = """
    SELECT c.amount, c.rcpt_date, f.filer_naml, f.filer_id, c.filing_id, c.amend_id,
           c.unmatched_496_in_period, c.possible_duplicate_496
    FROM contributions c
    LEFT JOIN filings f
      ON f.ingest_run_id = c.ingest_run_id AND f.filing_id = c.filing_id
    WHERE c.ingest_run_id = $1
      AND #{where |> Enum.reverse() |> Enum.join(" AND ")}
    ORDER BY c.rcpt_date
    LIMIT #{@gifts_per_group_limit}
    """

    %{rows: rows} = Repo.query!(sql, params)

    Enum.map(rows, fn [
                        amount,
                        rcpt_date,
                        filer_naml,
                        filer_id,
                        filing_id,
                        amend_id,
                        unmatched?,
                        dup?
                      ] ->
      flag_label =
        cond do
          unmatched? -> "unmatched 496"
          dup? -> "possible duplicate 496"
          true -> nil
        end

      %{
        amount: amount,
        rcpt_date: rcpt_date,
        recipient: filer_naml || "(no cover page)",
        recipient_filer_id: filer_id,
        filing_id: filing_id,
        amend_id: amend_id,
        flag_label: flag_label,
        pdf_url: pdf_url(filing_id, amend_id)
      }
    end)
  end

  defp pdf_url(filing_id, amend_id) do
    :io_lib.format(@pdf_url_format, [to_string(filing_id), to_string(amend_id)])
    |> IO.iodata_to_binary()
  end
end
