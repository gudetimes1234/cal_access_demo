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
  alias CalAccess.Repo
  alias CalAccess.Search

  @doc "Trigram name search over candidates only."
  def search(q) when is_binary(q) do
    FilerRegistry.search(q, types: ["CANDIDATE/OFFICEHOLDER"])
  end

  @doc """
  Returns `{:ok, %{filer_id, name, office, party, district, session_id,
  committees: [...]}}`, or `{:error, :not_found}`.

  Each committee map: `filer_id, name, link_type, link_desc, active,
  session_id, effect_dt, termination_dt, gift_total`.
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
      committees: committees(filer_id)
    }
  end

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
    ORDER BY active DESC, session_id DESC NULLS LAST, committee_filer_id
    """

    %{rows: rows} = Repo.query!(sql, [candidate_filer_id])

    Enum.map(rows, fn [
                        committee_filer_id,
                        link_type,
                        active,
                        session_id,
                        effect_dt,
                        termination_dt
                      ] ->
      %{
        filer_id: committee_link_filer_id(committee_filer_id),
        name: FilerRegistry.name(committee_filer_id) || "unresolved filer #{committee_filer_id}",
        link_type: link_type,
        link_desc: link_desc(link_type),
        active: active == 1,
        session_id: session_id,
        effect_dt: effect_dt,
        termination_dt: termination_dt,
        gift_total: gift_total(committee_filer_id)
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
