defmodule CalAccess.BallotMeasures do
  @moduledoc """
  Ballot measures (docs/rules.md "Ballot measures"). Statewide propositions
  are grouped by number within the cycle and carry the Secretary of State's
  official title; local measures group only when number, place and
  election all match; everything else is listed exactly as written.

  Never a total per measure or per side: one committee can work on several
  measures and money moves between committees.
  """

  alias CalAccess.Repo
  import CalAccess.Search, only: [cents_to_decimal: 1]

  @doc "Grouped measures: props first (by election, number), then local measures."
  def grouped do
    %{rows: rows} =
      Repo.query!(
        """
        SELECT group_key, kind, number, place, election, official_title, guide_url,
               support_n, oppose_n, unstated_n, largest_committee_cents
        FROM measures
        ORDER BY CASE kind WHEN 'prop' THEN 0 ELSE 1 END, election DESC,
                 CASE WHEN number GLOB '[0-9]*' THEN CAST(number AS INTEGER) END, number, place
        """,
        []
      )

    Enum.map(rows, &measure_row/1)
  end

  @doc "The measures with the largest single committee, both sides listed, for the home page."
  def biggest_fights(limit \\ 5) do
    %{rows: rows} =
      Repo.query!(
        """
        SELECT group_key, kind, number, place, election, official_title, guide_url,
               support_n, oppose_n, unstated_n, largest_committee_cents
        FROM measures WHERE support_n + oppose_n >= 2 ORDER BY largest_committee_cents DESC LIMIT ?
        """,
        [limit]
      )

    rows
    |> Enum.map(&measure_row/1)
    |> Enum.map(fn m -> Map.put(m, :sides, sides(m.key, 3, 0)) end)
  end

  @doc "One measure by key, with committees on each side, their totals and top donors; nil if unknown."
  def get(key) when is_binary(key) do
    %{rows: rows} =
      Repo.query!(
        """
        SELECT group_key, kind, number, place, election, official_title, guide_url,
               support_n, oppose_n, unstated_n, largest_committee_cents
        FROM measures WHERE group_key = ?
        """,
        [key]
      )

    case rows do
      [row] ->
        m = measure_row(row)
        Map.put(m, :sides, sides(key, 1000, 5))

      [] ->
        nil
    end
  end

  # Committees per side, largest received first, each with its top donors.
  defp sides(key, per_side, donors_each) do
    %{rows: rows} =
      Repo.query!(
        """
        SELECT l.sup_opp, l.filer_id, coalesce(t.name, f.display_name, l.filer_id),
               coalesce(t.clean_cents, 0), coalesce(t.gift_count, 0),
               group_concat(DISTINCT l.source), max(l.bal_name)
        FROM ballot_measure_links l
        LEFT JOIN committee_totals t ON t.filer_id = l.filer_id
        LEFT JOIN filers f ON f.filer_id = l.filer_id
        WHERE l.group_key = ?
        GROUP BY l.sup_opp, l.filer_id
        ORDER BY coalesce(t.clean_cents, 0) DESC, l.filer_id
        """,
        [key]
      )

    committees =
      Enum.map(rows, fn [so, fid, name, cents, gifts, sources, written] ->
        %{
          side: side(so),
          filer_id: fid,
          name: name,
          received: cents_to_decimal(cents),
          gifts: gifts,
          source: sources,
          name_as_written: written,
          top_donors: if(donors_each > 0, do: top_donors(fid, donors_each), else: [])
        }
      end)

    %{
      support: committees |> Enum.filter(&(&1.side == :support)) |> Enum.take(per_side),
      oppose: committees |> Enum.filter(&(&1.side == :oppose)) |> Enum.take(per_side),
      unstated: committees |> Enum.filter(&(&1.side == :unstated)) |> Enum.take(per_side)
    }
  end

  @doc "A committee's largest donor groups by clean gifts."
  def top_donors(filer_id, limit) do
    %{rows: rows} =
      Repo.query!(
        """
        SELECT g.id, g.donor_name, g.ctrib_city, sum(c.amount_cents)
        FROM filings f
        JOIN contributions c ON c.filing_id = f.filing_id
        JOIN donor_group_members dm ON dm.contribution_id = c.id
        JOIN donor_groups g ON g.id = dm.donor_group_id
        WHERE f.filer_id = ? AND c.unmatched_496_in_period = 0 AND c.possible_duplicate_496 = 0
        GROUP BY g.id ORDER BY sum(c.amount_cents) DESC LIMIT ?
        """,
        [filer_id, limit]
      )

    Enum.map(rows, fn [id, name, city, cents] ->
      %{group_id: id, name: name, city: city, total: cents_to_decimal(cents)}
    end)
  end

  @doc "Links that could not be grouped, exactly as written."
  def other do
    sql = """
    SELECT l.bal_num, l.bal_juris, l.elect_date,
           l.filer_id, coalesce(f.display_name, f.naml, l.filer_id), l.sup_opp, l.bal_name,
           l.hard_to_decide
    FROM ballot_measure_links l
    LEFT JOIN filers f ON f.filer_id = l.filer_id
    WHERE l.group_key IS NULL
    ORDER BY coalesce(l.bal_name, ''), l.bal_num, l.filer_id
    """

    %{rows: rows} = Repo.query!(sql, [])

    Enum.map(rows, fn [num, juris, elect, fid, name, so, bname, hard] ->
      %{
        filer_id: fid,
        name: name,
        stance: stance(so),
        name_as_written: bname,
        number: num,
        place: juris,
        election: elect,
        hard_to_decide: hard
      }
    end)
  end

  @doc "Measures linked to a committee (cover pages or its own name)."
  def for_filer(filer_id) when is_binary(filer_id) do
    sql = """
    SELECT l.bal_num, l.bal_name, l.bal_juris, l.sup_opp, l.elect_date, l.group_key, l.source,
           m.kind, m.number, m.official_title
    FROM ballot_measure_links l LEFT JOIN measures m ON m.group_key = l.group_key
    WHERE l.filer_id = ? ORDER BY l.elect_date DESC, l.bal_num
    """

    %{rows: rows} = Repo.query!(sql, [filer_id])

    Enum.map(rows, fn [num, name, juris, so, elect, key, source, kind, mnum, title] ->
      %{
        number: num,
        name: name,
        place: juris,
        stance: stance(so),
        election: elect,
        grouped?: key != nil,
        key: key,
        source: source,
        label: if(key, do: label(kind, mnum), else: nil),
        official_title: title
      }
    end)
  end

  def counts do
    %{rows: [[g, o, hard]]} =
      Repo.query!(
        """
        SELECT (SELECT count(*) FROM measures), sum(group_key IS NULL), sum(hard_to_decide IS NOT NULL)
        FROM ballot_measure_links
        """,
        []
      )

    %{groups: g || 0, other: o || 0, hard_to_decide: hard || 0}
  end

  @doc "\"Prop 33\" for statewide, \"Measure H\" for local."
  def label("prop", number), do: "Prop #{number}"
  def label(_, number), do: "Measure #{number}"

  defp measure_row([key, kind, num, place, elect, title, url, s, o, u, cents]) do
    %{
      key: key,
      kind: kind,
      number: num,
      place: place,
      election: elect,
      label: label(kind, num),
      official_title: title,
      guide_url: url,
      support_n: s,
      oppose_n: o,
      unstated_n: u,
      committees_n: s + o + u,
      largest_committee: cents_to_decimal(cents)
    }
  end

  defp side("S"), do: :support
  defp side("O"), do: :oppose
  defp side(_), do: :unstated

  defp stance("S"), do: "supports"
  defp stance("O"), do: "opposes"
  defp stance(_), do: "stance not given"
end
