defmodule CalAccess.CandidatesTest do
  use ExUnit.Case, async: true

  alias CalAccess.Candidates

  test "unknown filer" do
    assert Candidates.get("0") == {:error, :not_found}
  end

  test "a committee filer id (not a candidate) is not a candidate page" do
    assert Candidates.get("1457476") == {:error, :not_found}
  end

  test "Castillo controls one committee, itemized gift total matches the committee page" do
    {:ok, c} = Candidates.get("1445896")

    assert c.name == "LETICIA CASTILLO"
    assert c.office == "ASSEMBLY"
    assert c.party == "REPUBLICAN"
    assert c.district == "58"

    assert [committee] = c.committees
    assert committee.filer_id == "1457476"
    assert committee.name == "CASTILLO FOR ASSEMBLY 2024; LETICIA"
    assert committee.active == false
    assert committee.link_desc == "candidate controls this committee"
    # Same sum CalAccess.Filers.committee("1457476").gifts.clean_total returns.
    assert Decimal.equal?(committee.gift_total, Decimal.new("10700.67"))
  end

  test "a candidate with two committees lists both" do
    {:ok, c} = Candidates.get("1401837")

    assert c.office == "not reported"
    assert c.party == "NO PARTY PREFERENCE"
    assert c.district == "not reported"

    ids = c.committees |> Enum.map(& &1.filer_id) |> Enum.sort()
    assert ids == ["1402496", "1421242"]
  end

  test "a candidate with no resolvable committee shows none, not a guess" do
    {:ok, c} = Candidates.get("1000001")
    assert c.office == "JUDGE"
    assert c.committees == []
  end

  test "controlling_candidate/1 finds Castillo for her committee, nil otherwise" do
    assert %{filer_id: "1445896", name: "LETICIA CASTILLO"} =
             Candidates.controlling_candidate("1457476")

    assert Candidates.controlling_candidate("9999999") == nil
  end
end
