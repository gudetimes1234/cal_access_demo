defmodule CalAccess.Explore do
  @moduledoc """
  Precomputed browse lists (prompts/21-explore-by-clicking.md, docs/rules.md
  "Explore lists"). Every number here is "itemized gifts we loaded,
  2023-2024", clean gifts only, from the tables DuckDB builds in
  priv/sections/60_explore. Nothing is summed at request time except the
  donor page's per-recipient grouping, which is bounded by one donor's rows.
  """
  alias CalAccess.Repo
  import CalAccess.Search, only: [cents_to_decimal: 1]

  @page 50
  @pdf_url_format "https://cal-access.sos.ca.gov/PDFGen/pdfgen.prg?filingid=~s&amendid=~s"

  @doc "Top donor groups by clean total."
  def top_donors(limit \\ 10), do: donors(%{"sort" => "amount", "page" => "1"}, limit).rows

  @doc "Top committees by clean gifts received."
  def top_committees(limit \\ 10),
    do: committees(%{"sort" => "amount", "page" => "1"}, limit).rows

  @doc "Largest single clean gifts, with who gave and who got it."
  def biggest_gifts(limit \\ 10) do
    %{rows: rows} =
      Repo.query!(
        """
        SELECT c.amount_cents, c.rcpt_date, c.donor_name, c.ctrib_city, c.ctrib_emp,
               c.recipient_naml, f.filer_id, c.filing_id, c.amend_id, g.id
        FROM contributions c INDEXED BY contributions_amount_idx
        LEFT JOIN filings f ON f.filing_id = c.filing_id
        LEFT JOIN donor_group_members dm ON dm.contribution_id = c.id
        LEFT JOIN donor_groups g ON g.id = dm.donor_group_id
        WHERE c.unmatched_496_in_period = 0 AND c.possible_duplicate_496 = 0
        ORDER BY c.amount_cents DESC, c.id
        LIMIT ?
        """,
        [limit]
      )

    Enum.map(rows, fn [cents, date, donor, city, emp, recip, filer_id, filing_id, amend_id, gid] ->
      %{
        amount: cents_to_decimal(cents),
        rcpt_date: date,
        donor_name: donor,
        donor_group_id: gid,
        city: city,
        employer: emp,
        recipient: recip,
        recipient_filer_id: filer_id,
        pdf_url: pdf_url(filing_id, amend_id)
      }
    end)
  end

  @doc """
  Donor list page. Params: sort (amount | name), page, city, employer (exact
  display text, case-insensitive). Returns rows, page, more?.
  """
  def donors(params, limit \\ @page) do
    {order, _} =
      sort(params["sort"], %{
        "amount" => "g.clean_cents DESC, g.id",
        "name" => "g.donor_name COLLATE NOCASE, g.id"
      })

    page = page(params["page"])

    {where, args} =
      [
        {"g.city_key = ?", fold_param(params["city"])},
        {"g.emp_key = ?", fold_param(params["employer"])},
        {"g.clean_cents > 0", true}
      ]
      |> where()

    %{rows: rows} =
      Repo.query!(
        """
        SELECT g.id, g.donor_name, g.ctrib_city, g.ctrib_emp, g.entity_cd, g.clean_cents, g.gift_count, g.recipient_count
        FROM donor_groups g #{where} ORDER BY #{order} LIMIT ? OFFSET ?
        """,
        args ++ [limit + 1, (page - 1) * limit]
      )

    rows =
      Enum.map(rows, fn [id, name, city, emp, entity, cents, n, r] ->
        %{
          id: id,
          name: name,
          city: city,
          employer: emp,
          entity_cd: entity,
          total: cents_to_decimal(cents),
          gifts: n,
          recipients: r
        }
      end)

    %{rows: Enum.take(rows, limit), page: page, more?: length(rows) > limit}
  end

  @doc "Committee list page. Params: sort (amount | name), page."
  def committees(params, limit \\ @page) do
    {order, _} =
      sort(params["sort"], %{
        "amount" => "t.clean_cents DESC, t.filer_id",
        "name" => "t.name COLLATE NOCASE, t.filer_id"
      })

    page = page(params["page"])

    %{rows: rows} =
      Repo.query!(
        """
        SELECT t.filer_id, t.name, t.clean_cents, t.gift_count, t.donor_count
        FROM committee_totals t WHERE t.gift_count > 0 ORDER BY #{order} LIMIT ? OFFSET ?
        """,
        [limit + 1, (page - 1) * limit]
      )

    rows =
      Enum.map(rows, fn [fid, name, cents, n, d] ->
        %{filer_id: fid, name: name, total: cents_to_decimal(cents), gifts: n, donors: d}
      end)

    %{rows: Enum.take(rows, limit), page: page, more?: length(rows) > limit}
  end

  @doc "City list page. Params: sort (amount | name), page."
  def cities(params, limit \\ @page) do
    {order, _} =
      sort(params["sort"], %{
        "amount" => "clean_cents DESC, city",
        "name" => "display_city COLLATE NOCASE"
      })

    page = page(params["page"])

    %{rows: rows} =
      Repo.query!(
        "SELECT display_city, state, clean_cents, gift_count, donor_count FROM city_totals ORDER BY #{order} LIMIT ? OFFSET ?",
        [limit + 1, (page - 1) * limit]
      )

    rows =
      Enum.map(rows, fn [city, st, cents, n, d] ->
        %{city: city, state: st, total: cents_to_decimal(cents), gifts: n, donors: d}
      end)

    %{rows: Enum.take(rows, limit), page: page, more?: length(rows) > limit}
  end

  @doc """
  Employer list page. Real employers first; blank, None, N/A, Retired and
  similar placeholders are returned separately in `placeholders`.
  """
  def employers(params, limit \\ @page) do
    {order, _} =
      sort(params["sort"], %{
        "amount" => "clean_cents DESC, employer",
        "name" => "display_employer COLLATE NOCASE"
      })

    page = page(params["page"])

    %{rows: rows} =
      Repo.query!(
        "SELECT display_employer, clean_cents, gift_count, donor_count FROM employer_totals WHERE is_placeholder = 0 ORDER BY #{order} LIMIT ? OFFSET ?",
        [limit + 1, (page - 1) * limit]
      )

    %{rows: ph} =
      Repo.query!(
        "SELECT display_employer, clean_cents, gift_count, donor_count FROM employer_totals WHERE is_placeholder = 1 ORDER BY clean_cents DESC",
        []
      )

    to_row = fn [emp, cents, n, d] ->
      %{employer: emp, total: cents_to_decimal(cents), gifts: n, donors: d}
    end

    %{
      rows: rows |> Enum.take(limit) |> Enum.map(to_row),
      placeholders: if(page == 1, do: Enum.map(ph, to_row), else: []),
      page: page,
      more?: length(rows) > limit
    }
  end

  @doc "One donor group by id, or nil."
  def donor_group(id) do
    %{rows: rows} =
      Repo.query!(
        "SELECT id, donor_name, ctrib_naml, ctrib_namf, ctrib_city, ctrib_emp, entity_cd, clean_cents, gift_count, flagged_count, recipient_count, spellings FROM donor_groups WHERE id = ?",
        [id]
      )

    case rows do
      [[id, name, naml, namf, city, emp, entity, cents, n, fl, r, sp]] ->
        %{
          spellings: sp,
          id: id,
          name: name,
          naml: naml,
          namf: namf,
          city: city,
          employer: emp,
          entity_cd: entity,
          total: cents_to_decimal(cents),
          gifts: n,
          flagged: fl,
          recipients: r
        }

      [] ->
        nil
    end
  end

  @doc "Donor group id for a (naml, namf, city, employer) key, or nil."
  def donor_group_id(naml, namf, city, emp) do
    %{rows: rows} =
      Repo.query!(
        "SELECT id FROM donor_groups WHERE name_key = ? AND city_key = ? AND emp_key = ?",
        [
          CalAccess.Search.fold(naml) <> "|" <> CalAccess.Search.fold(namf),
          CalAccess.Search.fold(city),
          CalAccess.Search.fold(emp)
        ]
      )

    case rows,
      do: (
        [[id]] -> id
        _ -> nil
      )
  end

  @doc """
  A donor's gifts grouped by recipient committee, largest recipient first.
  Flagged gifts are listed under each recipient with a label and are in no
  subtotal.
  """
  def donor_gifts_by_recipient(%{id: group_id}) do
    %{rows: rows} =
      Repo.query!(
        """
        SELECT f.filer_id, coalesce(c.recipient_naml, f.filer_naml, '(recipient not on file)'),
               c.amount_cents, c.rcpt_date, c.filing_id, c.amend_id,
               c.unmatched_496_in_period, c.possible_duplicate_496, c.date_outside_period
        FROM donor_group_members dm
        JOIN contributions c ON c.id = dm.contribution_id
        LEFT JOIN filings f ON f.filing_id = c.filing_id
        WHERE dm.donor_group_id = ?
        ORDER BY c.amount_cents DESC, c.rcpt_date DESC
        """,
        [group_id]
      )

    rows
    |> Enum.map(fn [fid, rname, cents, date, filing_id, amend_id, un, dup, typo] ->
      %{
        recipient_filer_id: fid,
        recipient: rname,
        amount: cents_to_decimal(cents),
        cents: cents,
        rcpt_date: date,
        pdf_url: pdf_url(filing_id, amend_id),
        flag_label: flag_label(un, dup),
        date_may_be_typo: typo == 1
      }
    end)
    |> Enum.group_by(&{&1.recipient_filer_id, &1.recipient})
    |> Enum.map(fn {{fid, rname}, gifts} ->
      {clean, flagged} = Enum.split_with(gifts, &is_nil(&1.flag_label))

      %{
        recipient_filer_id: fid,
        recipient: rname,
        subtotal: clean |> Enum.map(& &1.cents) |> Enum.sum() |> cents_to_decimal(),
        clean_gifts: clean,
        flagged_gifts: flagged
      }
    end)
    |> Enum.sort_by(&{Decimal.to_float(&1.subtotal), &1.recipient}, :desc)
  end

  @doc """
  A random committee filer that has at least one clean gift. Only rows of
  `committee_totals` qualify, and those are filers of campaign disclosure
  filings (committees), never individual donors.
  """
  def random_committee_id do
    %{rows: rows} =
      Repo.query!(
        "SELECT filer_id FROM committee_totals WHERE gift_count > 0 ORDER BY random() LIMIT 1",
        []
      )

    case rows,
      do: (
        [[id]] -> id
        _ -> nil
      )
  end

  # Statewide offices, in the order California's own ballot lists them
  # (prompt 25 part B). /candidates puts these first, then Senate and
  # Assembly, then every other office by candidate count, then the
  # state's "not reported"/"N/A" gaps last.
  @statewide_offices [
    "GOVERNOR",
    "LIEUTENANT GOVERNOR",
    "SECRETARY OF STATE",
    "CONTROLLER",
    "TREASURER",
    "ATTORNEY GENERAL",
    "INSURANCE COMMISSIONER",
    "SUPERINTENDENT OF PUBLIC INSTRUCTION",
    "MEMBER BOARD OF EQUALIZATION"
  ]

  def statewide_offices, do: @statewide_offices

  @doc """
  Distinct offices with candidate counts (for browse by office).
  Statewide offices first, then Senate/Assembly, then everything else by
  candidate count, then the gaps ('N/A', 'not reported') last.
  """
  def offices do
    %{rows: rows} =
      Repo.query!("SELECT office, count(*) FROM candidates GROUP BY office", [])

    rows
    |> Enum.map(fn [o, n] -> %{office: o, candidates: n} end)
    |> Enum.sort_by(&office_rank/1)
  end

  defp office_rank(%{office: office, candidates: n}) do
    cond do
      office in ["N/A", "not reported"] -> {4, 0, office}
      i = Enum.find_index(@statewide_offices, &(&1 == office)) -> {0, i, office}
      office == "STATE SENATE" -> {1, 0, office}
      office == "ASSEMBLY" -> {1, 1, office}
      true -> {2, -n, office}
    end
  end

  @doc "Districts within an office, with candidate counts."
  def districts(office) do
    %{rows: rows} =
      Repo.query!(
        "SELECT district, count(*) FROM candidates WHERE office = ? GROUP BY district ORDER BY CASE WHEN district IN ('N/A', 'not reported') THEN 1 ELSE 0 END, length(district), district",
        [office]
      )

    Enum.map(rows, fn [d, n] -> %{district: d, candidates: n} end)
  end

  @doc """
  Candidates in an office and district, with party and name, sorted by
  name. Each row also carries `same_name` -- another candidate filer (in
  or out of this office/district) is on file under the exact same name.
  """
  def candidates_in(office, district) do
    %{rows: rows} =
      Repo.query!(
        """
        SELECT c.filer_id, coalesce(fl.display_name, c.filer_id), c.party
        FROM candidates c LEFT JOIN filers fl ON fl.filer_id = c.filer_id
        WHERE c.office = ? AND c.district = ?
        ORDER BY 2 COLLATE NOCASE
        """,
        [office, district]
      )

    names = Enum.map(rows, fn [_fid, name, _party] -> name end)
    shared = shared_candidate_names(names)

    Enum.map(rows, fn [fid, name, party] ->
      %{filer_id: fid, name: name, party: party, same_name: MapSet.member?(shared, fold(name))}
    end)
  end

  # Display names on file for more than one CANDIDATE/OFFICEHOLDER filer,
  # among the given names -- one grouped query, not N+1.
  defp shared_candidate_names([]), do: MapSet.new()

  defp shared_candidate_names(names) do
    names = names |> Enum.map(&fold/1) |> Enum.uniq()
    placeholders = Enum.map_join(names, ",", fn _ -> "?" end)

    sql = """
    SELECT upper(trim(f.display_name))
    FROM filers f JOIN candidates c ON c.filer_id = f.filer_id
    WHERE f.filer_type = 'CANDIDATE/OFFICEHOLDER' AND upper(trim(f.display_name)) IN (#{placeholders})
    GROUP BY 1
    HAVING count(*) > 1
    """

    %{rows: rows} = Repo.query!(sql, names)
    MapSet.new(rows, fn [n] -> n end)
  end

  defp fold(name), do: name |> to_string() |> String.trim() |> String.upcase()

  @doc "Distinct parties with candidate counts (browse by party)."
  def parties do
    %{rows: rows} =
      Repo.query!(
        "SELECT party, count(*) FROM candidates GROUP BY party ORDER BY CASE WHEN party IN ('N/A', 'not reported') THEN 1 ELSE 0 END, count(*) DESC, party",
        []
      )

    Enum.map(rows, fn [p, n] -> %{party: p, candidates: n} end)
  end

  @doc "Candidates of one party, sorted by name, paged."
  def candidates_of_party(party, params) do
    page = page(params["page"])

    %{rows: rows} =
      Repo.query!(
        """
        SELECT c.filer_id, coalesce(fl.display_name, c.filer_id), c.office, c.district
        FROM candidates c LEFT JOIN filers fl ON fl.filer_id = c.filer_id
        WHERE c.party = ? ORDER BY 2 COLLATE NOCASE LIMIT ? OFFSET ?
        """,
        [party, @page + 1, (page - 1) * @page]
      )

    rows =
      Enum.map(rows, fn [fid, name, o, d] ->
        %{filer_id: fid, name: name, office: o, district: d}
      end)

    %{rows: Enum.take(rows, @page), page: page, more?: length(rows) > @page}
  end

  def page_size, do: @page

  # -- helpers ---------------------------------------------------------------

  defp sort(key, choices) do
    case Map.fetch(choices, key || "amount") do
      {:ok, order} -> {order, key}
      :error -> {Map.fetch!(choices, "amount"), "amount"}
    end
  end

  defp page(p) do
    case Integer.parse(to_string(p || "1")) do
      {n, _} when n >= 1 and n <= 10_000 -> n
      _ -> 1
    end
  end

  defp fold_param(nil), do: nil

  defp fold_param(s) do
    case CalAccess.Search.fold(s) do
      "" -> nil
      k -> k
    end
  end

  defp where(clauses) do
    clauses = Enum.reject(clauses, fn {_, v} -> is_nil(v) end)
    sql = "WHERE " <> Enum.map_join(clauses, " AND ", &elem(&1, 0))
    args = clauses |> Enum.map(&elem(&1, 1)) |> Enum.reject(&(&1 == true))
    {sql, args}
  end

  defp flag_label(1, _), do: "unmatched 496"
  defp flag_label(_, 1), do: "possible duplicate 496"
  defp flag_label(_, _), do: nil

  defp pdf_url(filing_id, amend_id) do
    @pdf_url_format
    |> :io_lib.format([to_string(filing_id), to_string(amend_id)])
    |> IO.iodata_to_binary()
  end
end
