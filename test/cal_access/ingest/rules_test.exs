defmodule CalAccess.Ingest.RulesTest do
  use ExUnit.Case, async: true

  alias CalAccess.Ingest.Rules

  describe "cycle_range/1" do
    test "parses a valid odd-year cycle into a full-year date range" do
      assert Rules.cycle_range("2023-2024") == {~D[2023-01-01], ~D[2024-12-31]}
    end

    test "rejects a non-consecutive pair" do
      assert_raise ArgumentError, fn -> Rules.cycle_range("2023-2025") end
    end

    test "rejects an even starting year" do
      assert_raise ArgumentError, fn -> Rules.cycle_range("2024-2025") end
    end

    test "rejects a malformed string" do
      assert_raise ArgumentError, fn -> Rules.cycle_range("not-a-cycle") end
    end
  end

  describe "classify_496/2" do
    test "covered and matched -> superseded dup, no flags" do
      assert Rules.classify_496(true, true) == %{
               bucket: "superseded_496_dup",
               unmatched_496_in_period: false,
               possible_duplicate_496: false
             }
    end

    test "covered but not matched -> loaded, unmatched_496_in_period" do
      assert Rules.classify_496(true, false) == %{
               bucket: "loaded",
               unmatched_496_in_period: true,
               possible_duplicate_496: false
             }
    end

    test "not covered but matched -> loaded, possible_duplicate_496 (flagged, kept out of subtotal by the flag)" do
      assert Rules.classify_496(false, true) == %{
               bucket: "loaded",
               unmatched_496_in_period: false,
               possible_duplicate_496: true
             }
    end

    test "not covered and not matched -> loaded, no flags" do
      assert Rules.classify_496(false, false) == %{
               bucket: "loaded",
               unmatched_496_in_period: false,
               possible_duplicate_496: false
             }
    end
  end

  describe "bucket lists and counters" do
    test "every rcpt bucket maps to a counter" do
      for bucket <- Rules.rcpt_buckets() do
        assert is_atom(Rules.rcpt_counter(bucket))
      end
    end

    test "every cvr bucket maps to a counter" do
      for bucket <- Rules.cvr_buckets() do
        assert is_atom(Rules.cvr_counter(bucket))
      end
    end
  end
end
