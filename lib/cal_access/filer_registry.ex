defmodule CalAccess.FilerRegistry do
  @moduledoc """
  The shared `filers` / `filer_xrefs` tables (priv/sections/00_filers).
  A filer id found in filing data may be a legacy XREF id; resolve it first.
  """
  alias CalAccess.Repo

  @doc "Canonical filer id for any id that appears in filing data."
  def resolve(nil), do: nil

  def resolve(id) when is_binary(id) do
    case Repo.query!("SELECT filer_id FROM filer_xrefs WHERE xref_id = ?", [id]) do
      %{rows: [[canonical]]} -> canonical
      _ -> id
    end
  end

  @doc "The filers row (as a map) for any id, or nil."
  def get(id) when is_binary(id) do
    sql = """
    SELECT filer_id, filer_type, status, naml, namf, display_name, effect_dt, name_rows
    FROM filers WHERE filer_id = ?
    """

    case Repo.query!(sql, [resolve(id)]) do
      %{rows: [[fid, type, status, naml, namf, name, dt, n]]} ->
        %{
          filer_id: fid,
          filer_type: type,
          status: status,
          naml: naml,
          namf: namf,
          display_name: name,
          effect_dt: dt,
          name_rows: n
        }

      _ ->
        nil
    end
  end

  @doc "Display name for any id, or nil when the registry has no row."
  def name(id) when is_binary(id) do
    case get(id) do
      %{display_name: n} -> n
      nil -> nil
    end
  end

  @doc "Trigram name search over filers, optionally limited to filer types."
  def search(q, opts \\ []) when is_binary(q) do
    q = String.trim(q)
    types = Keyword.get(opts, :types)
    limit = Keyword.get(opts, :limit, 50)

    if String.length(q) < 3 do
      {:error, :too_short}
    else
      words = q |> String.split(~r/\s+/, trim: true) |> Enum.map(&String.downcase/1)
      {fts, short} = Enum.split_with(words, &(String.length(&1) >= 3))

      match = Enum.map_join(fts, " AND ", &("\"" <> String.replace(&1, "\"", "\"\"") <> "\""))
      like_sql = Enum.map_join(short, "", fn _ -> " AND f.display_name LIKE ?" end)
      like_params = Enum.map(short, &("%" <> &1 <> "%"))

      {type_sql, type_params} =
        case types do
          nil ->
            {"", []}

          list ->
            {" AND f.filer_type IN (" <> Enum.map_join(list, ",", fn _ -> "?" end) <> ")", list}
        end

      {from, params} =
        if fts == [],
          do: {"FROM filers f WHERE 1=1", []},
          else:
            {"FROM filers f JOIN (SELECT rowid AS id FROM filers_fts WHERE filers_fts MATCH ?) m ON m.id = f.id WHERE 1=1",
             [match]}

      sql = """
      SELECT f.filer_id, f.filer_type, f.status, f.display_name
      #{from}#{like_sql}#{type_sql}
      ORDER BY lower(f.display_name), f.filer_id
      LIMIT #{limit + 1}
      """

      %{rows: rows} = Repo.query!(sql, params ++ like_params ++ type_params)

      rows =
        Enum.map(rows, fn [id, t, s, n] ->
          %{filer_id: id, filer_type: t, status: s, display_name: n}
        end)

      {:ok, %{rows: Enum.take(rows, limit), truncated: length(rows) > limit}}
    end
  end
end
