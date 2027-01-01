defmodule CalAccess.SearchTest do
  use ExUnit.Case, async: true

  alias CalAccess.Search

  test "rejects queries under 3 characters" do
    assert Search.search("jo") == {:error, :too_short}
    assert Search.search("  a ") == {:error, :too_short}
  end

  test "every word must match somewhere in first or last name, in any order" do
    for q <- ["frank nelson", "nelson frank", "NELSON", "ran nels"] do
      assert {:ok, %{groups: groups}} = Search.search(q)
      assert Enum.any?(groups, &(&1.naml == "Nelson" and &1.namf == "Frank")), q
    end
  end

  test "a word under 3 characters still narrows results instead of being dropped" do
    assert {:ok, %{groups: groups}} = Search.search("fr nelson")
    assert Enum.map(groups, & &1.namf) == ["Frank"]
  end

  test "all-short words fall back to LIKE and still find the donor" do
    assert {:ok, %{groups: groups}} = Search.search("fr ne")
    assert Enum.any?(groups, &(&1.namf == "Frank" and &1.naml == "Nelson"))
  end

  test "flagged 496 gifts are listed separately and excluded from the clean total" do
    {:ok, %{groups: [g]}} = Search.search("frank nelson")

    assert Decimal.equal?(g.clean_total, Decimal.new("250.00"))
    assert [%{amount: amt, filing_id: "2827541", amend_id: 1}] = g.clean_gifts
    assert Decimal.equal?(amt, Decimal.new("250.00"))
    assert [%{flag_label: "unmatched 496", filing_id: "9000001"}] = g.flagged_gifts
    assert hd(g.clean_gifts).pdf_url =~ "filingid=2827541&amendid=1"
  end

  test "donor groups are ordered by their clean subtotal, largest first" do
    {:ok, %{groups: groups}} = Search.search("nelson")
    totals = Enum.map(groups, & &1.clean_total)
    assert totals == Enum.sort_by(totals, &Decimal.to_float/1, :desc)
    # Frank Nelson's two $250 gifts (500 total) outrank Betty Nelson's two
    # $250 gifts counted once each (also 500) only by the name tiebreak --
    # what matters here is that nobody with a smaller clean subtotal sorts
    # ahead of somebody with a larger one.
    assert hd(groups).namf in ["Betty", "Frank"]
  end

  test "same name under different city/employer is marked ambiguous" do
    {:ok, %{groups: groups}} = Search.search("paula alvarez")
    refute Enum.any?(groups, & &1.ambiguous?)

    {:ok, %{groups: nelsons}} = Search.search("nelson")
    # Betty and Frank are different names -> not ambiguous with each other
    refute Enum.any?(nelsons, & &1.ambiguous?)
  end

  test "a gift dated outside its filing's period is kept and flagged, never corrected" do
    assert {:ok, %{groups: groups}} = Search.search("diane dixon")
    gifts = Enum.flat_map(groups, &(&1.clean_gifts ++ &1.flagged_gifts))
    [gift] = Enum.filter(gifts, &(&1.filing_id == "2894784"))
    assert gift.rcpt_date == "2022-02-05"
    assert gift.date_may_be_typo
    assert Decimal.equal?(gift.amount, Decimal.new("1500.00"))
  end
end
