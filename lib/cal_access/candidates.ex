defmodule CalAccess.Candidates do
  @moduledoc """
  Candidate pages: office/party/district (`candidates`, from
  `FILER_TO_FILER_TYPE_CD`) and the committees a candidate controls
  (`candidate_links`, from `FILER_LINKS_CD`). See docs/rules.md
  "Candidates" for the counting rule -- neither source table has
  amendments, and direction (which side is the candidate) is resolved by
  `filer_type`, not `FILER_ID_A`/`FILER_ID_B` position.

  The itemized gift total shown per committee here is the exact same query
  `CalAccess.Filers.committee/2` uses for `clean_total` (contributions
  joined through filings, excluding `unmatched_496_in_period` and
  `possible_duplicate_496`), so the two pages never disagree. It is never
  called "total raised" -- see `lib/cal_access_web/live/candidate_live.ex`.
  """

  alias CalAccess.FilerRegistry
  alias CalAccess.MoneyOut
  alias CalAccess.Repo
  alias CalAccess.Search

  @doc """
  Trigram name search over candidates only, enriched with `office`,
  `district`, `party` (nil-safe -- a candidate search result is only as
  good as `FilerRegistry.search/2`'s match) and `same_name` (another
  candidate filer shares the display_name).
  """
  def search(q) when is_binary(q) do
    case FilerRegistry.search(q, types: ["CANDIDATE/OFFICEHOLDER"]) do
      {:ok, %{rows: rows} = result} ->
        shared = shared_names(Enum.map(rows, & &1.display_name))

        rows =
          Enum.map(rows, fn row ->
            attrs = attrs(row.filer_id)

            Map.merge(row, %{
              office: attrs.office,
              district: attrs.district,
              party: attrs.party,
              same_name: MapSet.member?(shared, fold(row.display_name))
            })
          end)

        {:ok, %{result | rows: rows}}

      other ->
        other
    end
  end

  @doc """
  Returns `{:ok, %{filer_id, name, office, party, district, session_id,
  other_names: [...], same_name: [...], committees: [...], races: [...]}}`,
  or `{:error, :not_found}`.

  Each committee map: `filer_id, name, link_type, link_desc, active,
  session_id, effect_dt, termination_dt, status, closed_on, has_reports,
  gift_total, spent, cash`. `status` is `:active`, `:closed` or `:unknown`
  and `closed_on` the ISO closing date when known -- see docs/rules.md
  "Candidate committee status and races": `candidate_links.active` only
  means the link has no end date, so committee status comes from the
  committee's own `filers.status`/`effect_dt`, not that flag.
  """
  def get(filer_id) when is_binary(filer_id) do
    canonical = FilerRegistry.resolve(filer_id)

    case FilerRegistry.get(canonical) do
      %{filer_type: "CANDIDATE/OFFICEHOLDER"} = filer ->
        {:ok, build(canonical, filer)}

      _ ->
        {:error, :not_found}
    end
  end

  @doc "The candidate who controls `committee_filer_id`, or nil."
  def controlling_candidate(committee_filer_id) when is_binary(committee_filer_id) do
    canonical = FilerRegistry.resolve(committee_filer_id)

    sql = """
    SELECT candidate_filer_id FROM candidate_links
    WHERE committee_filer_id = ?
    ORDER BY active DESC, effect_dt DESC NULLS LAST
    LIMIT 1
    """

    case Repo.query!(sql, [canonical]) do
      %{rows: [[candidate_filer_id]]} ->
        case FilerRegistry.get(candidate_filer_id) do
          nil -> nil
          f -> %{filer_id: candidate_filer_id, name: f.display_name}
        end

      _ ->
        nil
    end
  end

  defp build(filer_id, filer) do
    attrs = attrs(filer_id)

    %{
      filer_id: filer_id,
      name: filer.display_name,
      office: attrs.office,
      party: attrs.party,
      district: attrs.district,
      session_id: attrs.session_id,
      other_names: other_names(filer_id),
      same_name: same_name_candidates(filer_id, filer.display_name),
      committees: committees(filer_id),
      races: races(filer_id)
    }
  end

  # Other names this candidate filer has been on file under
  # (priv/sections/10_candidates load.sql), oldest first.
  defp other_names(filer_id) do
    sql = "SELECT name FROM candidate_names WHERE filer_id = ? ORDER BY effect_dt, name"
    %{rows: rows} = Repo.query!(sql, [filer_id])
    Enum.map(rows, fn [name] -> name end)
  end

  # Other CANDIDATE/OFFICEHOLDER filers on file under the exact same
  # display_name. Never merged -- they may be different people.
  defp same_name_candidates(filer_id, display_name) do
    sql = """
    SELECT f.filer_id, f.display_name, c.office, c.district
    FROM filers f JOIN candidates c ON c.filer_id = f.filer_id
    WHERE f.filer_type = 'CANDIDATE/OFFICEHOLDER'
      AND upper(trim(f.display_name)) = upper(trim(?))
      AND f.filer_id <> ?
    ORDER BY f.filer_id
    """

    %{rows: rows} = Repo.query!(sql, [display_name, filer_id])

    Enum.map(rows, fn [fid, name, office, district] ->
      %{filer_id: fid, name: name, office: office, district: district}
    end)
  end

  # Display names shared by more than one CANDIDATE/OFFICEHOLDER filer,
  # among the given names -- one grouped query, not N+1.
  defp shared_names([]), do: MapSet.new()

  defp shared_names(names) do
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

  defp attrs(filer_id) do
    sql = "SELECT office, party, district, session_id FROM candidates WHERE filer_id = ?"

    case Repo.query!(sql, [filer_id]) do
      %{rows: [[office, party, district, session_id]]} ->
        %{office: office, party: party, district: district, session_id: session_id}

      %{rows: []} ->
        %{
          office: "not reported",
          party: "not reported",
          district: "not reported",
          session_id: nil
        }
    end
  end

  defp committees(candidate_filer_id) do
    sql = """
    SELECT committee_filer_id, link_type, active, session_id, effect_dt, termination_dt
    FROM candidate_links
    WHERE candidate_filer_id = ?
    ORDER BY committee_filer_id
    """

    %{rows: rows} = Repo.query!(sql, [candidate_filer_id])

    rows
    |> Enum.map(fn [
                     committee_filer_id,
                     link_type,
                     active,
                     session_id,
                     effect_dt,
                     termination_dt
                   ] ->
      {status, closed_on} = committee_status(committee_filer_id)

      %{
        filer_id: committee_link_filer_id(committee_filer_id),
        name: FilerRegistry.name(committee_filer_id) || "unresolved filer #{committee_filer_id}",
        link_type: link_type,
        link_desc: link_desc(link_type),
        active: active == 1,
        session_id: session_id,
        effect_dt: effect_dt,
        termination_dt: termination_dt,
        status: status,
        closed_on: closed_on,
        has_reports: has_reports?(committee_filer_id),
        gift_total: gift_total(committee_filer_id),
        spent: MoneyOut.spending_sum(committee_filer_id),
        cash: MoneyOut.latest_cash(committee_filer_id)
      }
    end)
    |> Enum.sort_by(fn c ->
      {if(c.has_reports, do: 0, else: 1), -Decimal.to_float(c.gift_total)}
    end)
  end

  # Committee status comes from the committee's own `filers.status` /
  # `effect_dt` -- never `candidate_links.active`, which only means the
  # *link* row has no `termination_dt` (a candidate can keep a link row
  # open years after the committee itself closed). See docs/rules.md
  # "Candidate committee status and races". `effect_dt` checked to equal
  # the committee's own termination date on all 10,359 terminated linked
  # committees.
  defp committee_status(committee_filer_id) do
    sql = "SELECT status, effect_dt FROM filers WHERE filer_id = ?"

    case Repo.query!(sql, [committee_filer_id]) do
      %{rows: [["ACTIVE", _effect_dt]]} -> {:active, nil}
      %{rows: [["TERMINATED", effect_dt]]} -> {:closed, effect_dt}
      _ -> {:unknown, nil}
    end
  end

  # Whether this committee filed anything at all for the loaded 2023-2024
  # window -- distinct from filing zero dollars. Same two-id pattern as
  # `gift_total/1` and `MoneyOut.spending_sum/1`.
  defp has_reports?(committee_filer_id) do
    sql = """
    SELECT count(*) FROM filings
    WHERE filer_id = ? OR filer_id IN (SELECT xref_id FROM filer_xrefs WHERE filer_id = ?)
    """

    %{rows: [[count]]} = Repo.query!(sql, [committee_filer_id, committee_filer_id])
    count > 0
  end

  @doc """
  Race history for `candidate_filer_id` from `candidate_races` (Form 501
  candidate intention statements), newest election first: `office,
  district, election_year, election_type, accept_limits`. Who won or lost
  each race is in no table of the export -- see docs/rules.md "Candidate
  committee status and races" and the gap listed on `/status`.
  """
  def races(candidate_filer_id) when is_binary(candidate_filer_id) do
    sql = """
    SELECT office, district, election_year, election_type, accept_limits
    FROM candidate_races
    WHERE filer_id = ?
    ORDER BY election_year DESC, executed_dt DESC
    """

    %{rows: rows} = Repo.query!(sql, [candidate_filer_id])

    Enum.map(rows, fn [office, district, election_year, election_type, accept_limits] ->
      %{
        office: office,
        district: district,
        election_year: election_year,
        election_type: election_type,
        accept_limits: accept_limits
      }
    end)
  end

  # The committee page URL keeps the id the gift data carries
  # (docs/decisions.md #2), which can be a legacy xref id even though
  # `candidate_links` stores the canonical id. Prefer a `filings.filer_id`
  # that actually resolves to this committee; fall back to the canonical id
  # itself (the committee page will say "no committee found" rather than
  # guess).
  defp committee_link_filer_id(committee_filer_id) do
    sql = """
    SELECT filer_id FROM filings
    WHERE filer_id = ? OR filer_id IN (SELECT xref_id FROM filer_xrefs WHERE filer_id = ?)
    LIMIT 1
    """

    case Repo.query!(sql, [committee_filer_id, committee_filer_id]) do
      %{rows: [[filer_id]]} -> filer_id
      %{rows: []} -> committee_filer_id
    end
  end

  defp link_desc("12011"), do: "candidate controls this committee"
  defp link_desc("-12011"), do: "controlling candidate"
  defp link_desc(other), do: other

  # `candidate_links.committee_filer_id` is canonical (resolved through
  # filer_xrefs when loaded); `filings.filer_id` is whatever the cover page
  # carried, sometimes the legacy xref id (docs/decisions.md #2). Match
  # both so this total is the exact same set of rows
  # `CalAccess.Filers.committee/2` would sum for that committee's own page.
  defp gift_total(committee_filer_id) do
    sql = """
    SELECT coalesce(sum(c.amount_cents), 0)
    FROM contributions c
    JOIN filings f ON f.filing_id = c.filing_id
    WHERE (f.filer_id = ? OR f.filer_id IN (SELECT xref_id FROM filer_xrefs WHERE filer_id = ?))
      AND c.unmatched_496_in_period = 0 AND c.possible_duplicate_496 = 0
    """

    %{rows: [[cents]]} = Repo.query!(sql, [committee_filer_id, committee_filer_id])
    Search.cents_to_decimal(cents)
  end
end
