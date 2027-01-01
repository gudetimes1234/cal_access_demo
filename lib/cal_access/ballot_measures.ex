defmodule CalAccess.BallotMeasures do
  @moduledoc """
  Ballot measures as the committees themselves wrote them on their cover
  pages (docs/rules.md "Ballot measures").

  Grouped only when measure number, place and election all clearly match;
  everything else is listed exactly as written under "Other measures".
  Never a total per measure.
  """

  alias CalAccess.Repo

  @doc "Grouped measures, newest election first, each with its committees."
  def grouped do
    sql = """
    SELECT l.group_key, l.bal_num, l.bal_juris, l.elect_date,
           l.filer_id, coalesce(f.display_name, f.naml, l.filer_id), l.sup_opp, l.bal_name
    FROM ballot_measure_links l
    LEFT JOIN filers f ON f.filer_id = l.filer_id
    WHERE l.group_key IS NOT NULL
    ORDER BY l.elect_date DESC, l.bal_juris, length(l.bal_num), l.bal_num, l.sup_opp DESC, l.filer_id
    """

    %{rows: rows} = Repo.query!(sql, [])

    rows
    |> Enum.chunk_by(fn [key | _] -> key end)
    |> Enum.map(fn [[key, num, juris, elect | _] | _] = chunk ->
      %{
        key: key,
        number: num,
        place: juris,
        election: elect,
        committees: Enum.map(chunk, &committee/1)
      }
    end)
  end

  @doc "Links that could not be grouped, exactly as written."
  def other do
    sql = """
    SELECT NULL, l.bal_num, l.bal_juris, l.elect_date,
           l.filer_id, coalesce(f.display_name, f.naml, l.filer_id), l.sup_opp, l.bal_name,
           l.hard_to_decide
    FROM ballot_measure_links l
    LEFT JOIN filers f ON f.filer_id = l.filer_id
    WHERE l.group_key IS NULL
    ORDER BY coalesce(l.bal_name, ''), l.bal_num, l.filer_id
    """

    %{rows: rows} = Repo.query!(sql, [])

    Enum.map(rows, fn [_, num, juris, elect, fid, name, so, bname, hard] ->
      committee([nil, num, juris, elect, fid, name, so, bname])
      |> Map.merge(%{number: num, place: juris, election: elect, hard_to_decide: hard})
    end)
  end

  @doc "Measures a committee wrote on its own cover pages."
  def for_filer(filer_id) when is_binary(filer_id) do
    sql = """
    SELECT bal_num, bal_name, bal_juris, sup_opp, elect_date, group_key
    FROM ballot_measure_links WHERE filer_id = ? ORDER BY elect_date DESC, bal_num
    """

    %{rows: rows} = Repo.query!(sql, [filer_id])

    Enum.map(rows, fn [num, name, juris, so, elect, key] ->
      %{
        number: num,
        name: name,
        place: juris,
        stance: stance(so),
        election: elect,
        grouped?: key != nil
      }
    end)
  end

  def counts do
    %{rows: [[g, o, hard]]} =
      Repo.query!(
        """
        SELECT count(DISTINCT group_key), sum(group_key IS NULL), sum(hard_to_decide IS NOT NULL)
        FROM ballot_measure_links
        """,
        []
      )

    %{groups: g || 0, other: o || 0, hard_to_decide: hard || 0}
  end

  defp committee([_, _, _, _, fid, name, so, bname]) do
    %{filer_id: fid, name: name, stance: stance(so), name_as_written: bname}
  end

  defp stance("S"), do: "supports"
  defp stance("O"), do: "opposes"
  defp stance(_), do: "stance not given"
end
