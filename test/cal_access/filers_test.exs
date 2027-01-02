defmodule CalAccess.FilersTest do
  use ExUnit.Case, async: true

  alias CalAccess.Filers

  test "unknown filer" do
    assert Filers.committee("0") == {:error, :not_found}
  end

  test "filing 2827541/1 reports the hand-checked SMRY totals next to our itemized sum" do
    {:ok, c} = Filers.committee("1457476")

    assert c.name == "CASTILLO FOR ASSEMBLY 2024; LETICIA"
    # 30 gifts on filing 2827541/1 + 1 on 2894784/0 (the date-rule fixture row)
    assert c.gifts.total_clean_count == 31
    assert c.gifts.total_flagged_count == 0
    # 29 Schedule A gifts ($4,303.67) + 1 Schedule C gift ($4,897.00) + $1,500.00 on 2894784
    assert Decimal.equal?(c.gifts.clean_total, Decimal.new("10700.67"))

    [f] = Enum.filter(c.filings.rows, &(&1.filing_id == "2827541"))
    assert f.amend_id == 1
    assert Decimal.equal?(f.smry.monetary.itemized, Decimal.new("4303.67"))
    assert Decimal.equal?(f.smry.monetary.unitemized, Decimal.new("1292.24"))
    assert Decimal.equal?(f.smry.monetary.total, Decimal.new("5595.91"))
    assert Decimal.equal?(f.smry.nonmonetary.itemized, Decimal.new("4897.00"))
    assert Decimal.equal?(f.smry.nonmonetary.total, Decimal.new("4897.00"))
    assert Decimal.equal?(f.smry.combined_total, Decimal.new("10492.91"))
  end

  test "gifts default to biggest amount first; flagged gifts stay out of the sum" do
    {:ok, c} = Filers.committee("1457476")
    amounts = Enum.map(c.gifts.clean, & &1.amount)
    assert amounts == Enum.sort(amounts, {:desc, Decimal})
    assert c.gifts.per_page == 10

    assert c.gifts.total_pages ==
             div(c.gifts.total_clean_count + 9, 10)

    {:ok, late} = Filers.committee("9999999")
    assert late.gifts.total_flagged_count == 1
    assert Decimal.equal?(late.gifts.clean_total, Decimal.new(0))
    assert [%{flag_label: "unmatched 496"}] = late.gifts.flagged
  end

  test "gifts can be sorted by date ascending instead" do
    {:ok, c} = Filers.committee("1457476", sort: :date, dir: :asc)
    dates = Enum.map(c.gifts.clean, & &1.rcpt_date)
    assert dates == Enum.sort(dates)
  end

  test "gifts can be filtered by type, which also narrows the sum and page count" do
    {:ok, all} = Filers.committee("1457476")
    {:ok, goods} = Filers.committee("1457476", type_filter: :goods)

    assert Enum.all?(goods.gifts.clean, &(&1.type_label == "Goods and services"))
    assert goods.gifts.filtered_count < all.gifts.filtered_count
    assert goods.gifts.filtered_count > 0
    # Unfiltered, full-committee totals are unaffected by the filter --
    # the Overview tab depends on this.
    assert Decimal.equal?(goods.gifts.clean_total, all.gifts.clean_total)
    assert goods.gifts.total_clean_count == all.gifts.total_clean_count
  end
end
