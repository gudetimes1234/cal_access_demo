defmodule CalAccess.BallotMeasuresTest do
  use ExUnit.Case, async: true

  alias CalAccess.BallotMeasures

  test "two committees group only when number, place and election all match" do
    [g] = BallotMeasures.grouped()
    assert g.number == "36" and g.place == "Statewide" and g.election == "2024-11-05"
    assert Enum.map(g.committees, & &1.filer_id) == ["1473129", "1474415"]
    assert Enum.map(g.committees, & &1.stance) == ["supports", "opposes"]
  end

  test "blank election keeps a Prop 36 committee out of the group, listed as written" do
    other = BallotMeasures.other()

    assert Enum.any?(
             other,
             &(&1.filer_id == "811267" and &1.number == "36" and &1.election == nil)
           )

    assert Enum.any?(other, &(&1.filer_id == "1430371" and &1.number == "YM"))
    assert BallotMeasures.counts() == %{groups: 1, other: 2, hard_to_decide: 2}
  end

  test "a committee lists the measures it named; an unknown one lists none" do
    [m] = BallotMeasures.for_filer("1473129")
    assert m.number == "36" and m.stance == "supports" and m.grouped?
    assert BallotMeasures.for_filer("9999999999") == []
  end
end
