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
    # Same numbers the committee page itself shows (committee_live_test.exs).
    assert Decimal.equal?(committee.spent, Decimal.new("1762.95"))

    assert committee.cash == %{
             amount: Decimal.new("3766.65"),
             rpt_date: "2023-08-29",
             thru_date: "2023-06-30"
           }

    assert committee.status == :closed
    assert committee.closed_on == "2025-09-05"
    assert committee.has_reports == true

    assert c.other_names == []
    assert c.same_name == []
  end

  test "other names on file, oldest first" do
    {:ok, c} = Candidates.get("1325100")
    assert c.name == "ANNA ESPANA"
    assert c.other_names == ["ANA ESPANA", "ANA L. ESPANA"]
  end

  test "two real candidates sharing a name are listed separately, never merged" do
    {:ok, secretary} = Candidates.get("1004722")
    assert secretary.name == "ADDIE MILLER"
    assert [other] = secretary.same_name
    assert other.filer_id == "1005553"
    assert other.office == "STATE SENATE"
    assert other.district == "20"

    {:ok, senate} = Candidates.get("1005553")
    assert [other2] = senate.same_name
    assert other2.filer_id == "1004722"
    assert other2.office == "SECRETARY OF STATE"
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

  test "search/1 enriches rows with office/district/party and flags shared names" do
    {:ok, %{rows: rows}} = Candidates.search("addie miller")
    assert length(rows) == 2
    assert Enum.all?(rows, & &1.same_name)
    offices = rows |> Enum.map(& &1.office) |> Enum.sort()
    assert offices == ["SECRETARY OF STATE", "STATE SENATE"]

    {:ok, %{rows: [castillo]}} = Candidates.search("castillo")
    assert castillo.office == "ASSEMBLY"
    assert castillo.same_name == false
  end
end
