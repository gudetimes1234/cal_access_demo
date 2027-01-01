defmodule CalAccess.Search do
  @moduledoc """
  Donor search over the shipped SQLite file (one file = one data release).

  Matching rules:
    * every whitespace-separated word in the query must match somewhere in
      the contributor's name -- `donor_name` is "FIRST LAST", so "frank
      nelson", "nelson frank" and "nelson" all find the same donor
    * matching is case-insensitive substring matching
    * words of 3+ characters go through the FTS5 trigram index
      (`donor_fts`); shorter words ("jo" in "jo smith") cannot use a
      trigram index, so they are applied as `LIKE '%jo%'` on top of the
      rows the longer words already narrowed down. A query whose words are
      all under 3 characters scans `donor_name` with LIKE -- slower, but
      never silently empty.

  Donors are grouped by `(ctrib_naml, ctrib_namf, ctrib_city, ctrib_emp)`.
  When the same `(ctrib_naml, ctrib_namf)` shows up under more than one
  `(city, employer)` pair, every group under that name is flagged
  `ambiguous?: true` ("same name, may be different people") since we cannot
  tell whether it is actually the same donor.

  Flagged Form 496 gifts (`unmatched_496_in_period` or
  `possible_duplicate_496`) are always returned separately from clean gifts
  and are never included in `clean_total` or any other computed total.

  Amounts are stored as integer cents and returned as `Decimal`.
  """

  alias CalAccess.Repo

  @min_query_length 3
  @min_fts_word_length 3
  @group_limit 50
  @gifts_per_group_limit 500

  @pdf_url_format "https://cal-access.sos.ca.gov/PDFGen/pdfgen.prg?filingid=~s&amendid=~s"
  # On a freshly woken Fly machine the first search competes with the boot
  # warm-up for disk and took 6 s; the pool default of 5 s then reported
  # "interrupted". Let a slow first search finish; the page says "Searching…".
  @query_timeout 20_000

  @doc """
  Searches donors by name.

  Returns:
    * `{:ok, %{groups: [group], truncated: boolean}}`
    * `{:error, :too_short}` if fewer than #{@min_query_length} characters
      were typed (after trimming)
  """
  def search(query_string) when is_binary(query_string) do
    trimmed = String.trim(query_string)

    if String.length(trimmed) < @min_query_length do
      {:error, :too_short}
    else
      tokens =
        trimmed
        |> String.split(~r/\s+/)
        |> Enum.map(&String.downcase/1)
        |> Enum.reject(&(&1 == ""))

      {:ok, do_search(tokens)}
    end
  end

  defp do_search(tokens) do
    {groups, truncated} = fetch_groups(tokens)
    groups = mark_ambiguous(groups)
    groups = Enum.map(groups, &attach_gifts/1)

    %{groups: groups, truncated: truncated}
  end

  defp fetch_groups(tokens) do
    {fts_words, short_words} =
      Enum.split_with(tokens, &(String.length(&1) >= @min_fts_word_length))

    like_clauses = Enum.map(short_words, fn _ -> "c.donor_name LIKE ?" end)
    like_params = Enum.map(short_words, &("%" <> &1 <> "%"))

    {from_sql, params} =
      case fts_words do
        [] ->
          {"FROM contributions c", like_params}

        words ->
          # FTS5 query: each word is a quoted string (internal quotes
          # doubled); AND means every word must match somewhere in the
          # trigram-indexed donor_name.
          match =
            Enum.map_join(words, " AND ", &("\"" <> String.replace(&1, "\"", "\"\"") <> "\""))

          {"""
           FROM contributions c
           JOIN (SELECT rowid AS id FROM donor_fts WHERE donor_fts MATCH ?) m ON m.id = c.id
           """, [match | like_params]}
      end

    where_sql =
      case like_clauses do
        [] -> ""
        clauses -> "WHERE " <> Enum.join(clauses, " AND ")
      end

    # Largest donor first: the reported subtotal only counts clean gifts
    # (never a flagged Form 496), so ranking and LIMIT happen on that same
    # sum -- never on the raw, possibly-flagged total, and never just on
    # the first 50 rows by name before the sums are known.
    # Groups are donor_groups (name, city, employer compared after
    # lower-casing, trimming and collapsing spaces; docs/rules.md "Explore
    # lists"); display spelling is the group's most common one.
    sql = """
    SELECT g.id, g.ctrib_naml, g.ctrib_namf, g.ctrib_city, g.ctrib_emp, g.spellings,
           sum(CASE WHEN c.unmatched_496_in_period = 0 AND c.possible_duplicate_496 = 0
                    THEN c.amount_cents ELSE 0 END) AS clean_cents
    #{from_sql}
    JOIN donor_group_members dm ON dm.contribution_id = c.id
    JOIN donor_groups g ON g.id = dm.donor_group_id
    #{where_sql}
    GROUP BY g.id
    ORDER BY clean_cents DESC, g.name_key, g.city_key, g.emp_key
    LIMIT #{@group_limit + 1}
    """

    %{rows: rows} = Repo.query!(sql, params, timeout: @query_timeout)

    groups =
      Enum.map(rows, fn [id, naml, namf, city, emp, spellings, clean_cents] ->
        %{
          group_id: id,
          naml: naml,
          namf: namf,
          city: city,
          employer: emp,
          spellings: spellings,
          clean_total: cents_to_decimal(clean_cents)
        }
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
      |> Enum.group_by(fn g -> name_key(g) end, fn g -> {g.city, g.employer} end)
      |> Map.new(fn {name, pairs} -> {name, Enum.uniq(pairs)} end)

    Enum.map(groups, fn g ->
      ambiguous? = length(Map.fetch!(pairs_per_name, name_key(g))) > 1
      Map.put(g, :ambiguous?, ambiguous?)
    end)
  end

  # `:clean_total` already comes from fetch_groups' own aggregate (the
  # same sum the groups were ranked by) -- never recomputed from this
  # possibly-truncated gift list, so a donor past the display limit can
  # never silently undercount their own subtotal.
  defp attach_gifts(group) do
    gifts = fetch_gifts(group)
    {clean, flagged} = Enum.split_with(gifts, &(&1.flag_label == nil))

    group
    |> Map.put(:clean_gifts, clean)
    |> Map.put(:flagged_gifts, flagged)
  end

  defp name_key(g), do: {fold(g.naml), fold(g.namf)}

  @doc "The grouping fold: lower-case, trim, collapse runs of spaces. Nothing looser."
  def fold(nil), do: ""
  def fold(s), do: s |> String.downcase() |> String.trim() |> String.replace(~r/\s+/, " ")

  defp fetch_gifts(%{group_id: id}) do
    sql = """
    SELECT c.amount_cents, c.rcpt_date, f.filer_naml, f.filer_id, c.filing_id, c.amend_id,
           c.unmatched_496_in_period, c.possible_duplicate_496, c.date_outside_period
    FROM donor_group_members dm
    JOIN contributions c ON c.id = dm.contribution_id
    LEFT JOIN filings f ON f.filing_id = c.filing_id
    WHERE dm.donor_group_id = ?
    ORDER BY c.rcpt_date, c.filing_id, c.amend_id, c.form_type, c.line_item
    LIMIT #{@gifts_per_group_limit}
    """

    %{rows: rows} = Repo.query!(sql, [id], timeout: @query_timeout)

    Enum.map(rows, fn [
                        cents,
                        rcpt_date,
                        filer_naml,
                        filer_id,
                        filing_id,
                        amend_id,
                        unmatched,
                        dup,
                        date_outside_period
                      ] ->
      flag_label =
        cond do
          unmatched == 1 -> "unmatched 496"
          dup == 1 -> "possible duplicate 496"
          true -> nil
        end

      %{
        amount: cents_to_decimal(cents),
        rcpt_date: rcpt_date,
        date_may_be_typo: date_outside_period == 1,
        recipient: filer_naml || "(no cover page)",
        recipient_filer_id: filer_id,
        filing_id: filing_id,
        amend_id: amend_id,
        flag_label: flag_label,
        pdf_url: pdf_url(filing_id, amend_id)
      }
    end)
  end

  @doc "Integer cents from the file -> Decimal dollars."
  def cents_to_decimal(nil), do: nil
  def cents_to_decimal(cents) when is_integer(cents) and cents >= 0, do: Decimal.new(1, cents, -2)
  def cents_to_decimal(cents) when is_integer(cents), do: Decimal.new(-1, -cents, -2)

  defp pdf_url(filing_id, amend_id) do
    :io_lib.format(@pdf_url_format, [to_string(filing_id), to_string(amend_id)])
    |> IO.iodata_to_binary()
  end
end
