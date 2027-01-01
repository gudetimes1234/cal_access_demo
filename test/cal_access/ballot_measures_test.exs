defmodule CalAccess.BallotMeasuresTest do
  use ExUnit.Case, async: true

  alias CalAccess.BallotMeasures

  test "statewide synonyms and a blank election all land under Prop 36 with its official title" do
    [g] = BallotMeasures.grouped()
    assert g.key == "P|36" and g.label == "Prop 36" and g.kind == "prop"
    assert g.official_title =~ "Allows Felony Charges"
    assert g.guide_url =~ "vigarchive.sos.ca.gov"
    assert g.support_n == 3 and g.oppose_n == 1
  end

  test "a measure page lists each side, what each committee received, and never a side total" do
    m = BallotMeasures.get("P|36")
    assert Enum.map(m.sides.oppose, & &1.filer_id) == ["1474415"]
    support_ids = Enum.map(m.sides.support, & &1.filer_id)
    assert "1457476" in support_ids and "1473129" in support_ids
    castillo = Enum.find(m.sides.support, &(&1.filer_id == "1457476"))
    assert Decimal.equal?(castillo.received, Decimal.new("10700.67"))
    assert castillo.source == "committee name"
    assert [%{name: "Katalin Antal"} | _] = castillo.top_donors
    refute Map.has_key?(m, :support_total)
    assert BallotMeasures.get("P|999") == nil
  end

  test "a local measure with a blank election stays under Other, as written" do
    other = BallotMeasures.other()
    assert Enum.any?(other, &(&1.filer_id == "1430371" and &1.number == "YM"))
    assert BallotMeasures.counts() == %{groups: 1, other: 1, hard_to_decide: 2}
  end

  test "a committee lists the measures it is linked to, with the label" do
    [m] = BallotMeasures.for_filer("1473129")
    assert m.number == "36" and m.stance == "supports" and m.grouped? and m.label == "Prop 36"
    assert BallotMeasures.for_filer("9999999999") == []
  end

  test "biggest fights need committees on both sides and carry both sides" do
    [f] = BallotMeasures.biggest_fights(5)
    assert f.key == "P|36"
    assert length(f.sides.support) == 3 and length(f.sides.oppose) == 1
  end
end
