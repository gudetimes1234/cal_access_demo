defmodule CalAccess.ExploreTest do
  use CalAccess.DataCase, async: true
  alias CalAccess.Explore

  # Fixture rows (test/support/fixture.sql): Katalin Antal, Riverside, gave
  # $4,897.00 to filing 2827541 (filer 1457476, Castillo for Assembly).
  test "top donors come from the precomputed groups, largest first" do
    [first | _] = Explore.top_donors(3)
    assert first.name == "Katalin Antal"
    assert Decimal.equal?(first.total, Decimal.new("4897.00"))
  end

  test "top committees exclude filers with no gifts" do
    rows = Explore.top_committees(10)
    assert Enum.any?(rows, &(&1.filer_id == "1457476"))
    refute Enum.any?(rows, &(&1.filer_id == "9999999" and &1.gifts == 0))
  end

  test "biggest gifts link donor group and recipient" do
    [g | _] = Explore.biggest_gifts(1)
    assert Decimal.equal?(g.amount, Decimal.new("4897.00"))
    assert g.recipient_filer_id == "1457476"
    assert is_integer(g.donor_group_id)
  end

  test "donor page groups gifts by recipient with subtotal of clean gifts only" do
    id = Explore.donor_group_id("Antal", "Katalin", "Riverside", "None")
    donor = Explore.donor_group(id)
    [r] = Explore.donor_gifts_by_recipient(donor)
    assert r.recipient_filer_id == "1457476"
    assert Decimal.equal?(r.subtotal, Decimal.new("4897.00"))
    assert r.flagged_gifts == []
  end

  test "donors can be filtered by city and sorted by name; unknown sort falls back to amount" do
    %{rows: rows} = Explore.donors(%{"city" => "riverside", "sort" => "name"})
    assert rows != [] and Enum.all?(rows, &(String.downcase(&1.city) == "riverside"))
    names = Enum.map(rows, & &1.name)
    assert names == Enum.sort_by(names, &String.downcase/1)

    %{rows: by_amount} = Explore.donors(%{"sort" => "bogus"})
    totals = Enum.map(by_amount, &Decimal.to_float(&1.total))
    assert totals == Enum.sort(totals, :desc)
  end

  test "donor group keys fold capitals and spaces, nothing looser" do
    id = Explore.donor_group_id("Antal", "Katalin", "Riverside", "None")
    assert id == Explore.donor_group_id("ANTAL", "  katalin ", "RIVERSIDE", "none")
    assert is_nil(Explore.donor_group_id("Antal", "Kat", "Riverside", "None"))
    assert %{rows: [_ | _]} = Explore.donors(%{"city" => "  RIVERSIDE "})
  end

  test "employers split placeholders from real employers" do
    %{rows: real, placeholders: ph} = Explore.employers(%{})
    assert Enum.any?(ph, &(&1.employer == "Retired"))
    assert Enum.any?(ph, &(&1.employer == "None"))
    assert Enum.any?(ph, &(&1.employer == "Self Employed"))

    refute Enum.any?(
             real,
             &(&1.employer in ["Retired", "None", "N/A", "(blank)", "Self Employed"])
           )
  end

  test "surprise me only returns a committee that has gifts" do
    id = Explore.random_committee_id()
    assert id in Enum.map(Explore.top_committees(100), & &1.filer_id)
  end

  test "offices: statewide first, then Senate/Assembly, then the rest, then the gaps last" do
    # Fixture data only has one statewide office (SECRETARY OF STATE), plus
    # STATE SENATE, ASSEMBLY, JUDGE, and the two gaps.
    offices = Explore.offices() |> Enum.map(& &1.office)

    secretary_idx = Enum.find_index(offices, &(&1 == "SECRETARY OF STATE"))
    senate_idx = Enum.find_index(offices, &(&1 == "STATE SENATE"))
    assembly_idx = Enum.find_index(offices, &(&1 == "ASSEMBLY"))
    judge_idx = Enum.find_index(offices, &(&1 == "JUDGE"))
    na_idx = Enum.find_index(offices, &(&1 == "N/A"))
    not_reported_idx = Enum.find_index(offices, &(&1 == "not reported"))

    assert secretary_idx == 0
    assert senate_idx == 1
    assert assembly_idx == 2
    assert judge_idx < na_idx
    assert judge_idx < not_reported_idx
    assert na_idx >= length(offices) - 2
    assert not_reported_idx >= length(offices) - 2
  end

  test "candidates_in/2 flags candidates who share a name with another candidate filer" do
    people = Explore.candidates_in("SECRETARY OF STATE", "N/A")
    assert addie = Enum.find(people, &(&1.filer_id == "1004722"))
    assert addie.same_name == true
  end
end
