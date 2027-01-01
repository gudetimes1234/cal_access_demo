defmodule CalAccess.LateFilingsTest do
  use ExUnit.Case, async: true

  alias CalAccess.LateFilings

  test "recent_contributions are newest first across all committees" do
    result = LateFilings.recent_contributions()
    dates = Enum.map(result.rows, & &1.rpt_date)
    assert dates == Enum.sort(dates, :desc)
    # 5 rows for filing 2983929 (amend 4) + 1 row for filing 2876772
    assert result.total_count == 6
  end

  test "filing 2983929 amend 4 -- the winning amendment -- is what's loaded" do
    result = LateFilings.recent_contributions()
    wicks = Enum.filter(result.rows, &(&1.filer_id == "1456909"))
    assert length(wicks) == 5
    assert Enum.all?(wicks, &(&1.amend_id == 4))
    assert Enum.all?(wicks, &(&1.direction == :received))

    total = Enum.reduce(wicks, Decimal.new(0), &Decimal.add(&2, &1.amount))
    assert Decimal.equal?(total, Decimal.new("14000.00"))
  end

  test "committee_contributions scopes to one filer_id" do
    result = LateFilings.committee_contributions("1457476")
    assert [c] = result.rows
    assert c.filing_id == "2876772"
    assert c.other_naml == "Essayli For Assembly 2024"
    assert Decimal.equal?(c.amount, Decimal.new("5500.00"))

    assert LateFilings.committee_contributions("0000000").rows == []
  end

  test "late independent expenditures carry the cover page's candidate/measure" do
    result = LateFilings.committee_independent_expenditures("1466863")
    assert [e] = result.rows
    assert e.cand_naml == "Acuna"
    assert e.sup_opp_cd == "S"
    assert Decimal.equal?(e.amount, Decimal.new("1080.00"))
  end

  test "slate mailer payments keep the payment and allocation rows separate" do
    result = LateFilings.committee_slate_mailer_payments("1439476")
    kinds = Enum.map(result.rows, & &1.kind) |> Enum.sort()
    assert kinds == ["allocation", "payment"]

    payment = Enum.find(result.rows, &(&1.kind == "payment"))
    allocation = Enum.find(result.rows, &(&1.kind == "allocation"))
    assert payment.payor_naml == "Common Sense Consulting, Inc."
    assert allocation.cand_naml == "Chris Parlier"
    # Same filing's payment and its allocation can carry the same dollar
    # figure -- never summed together into one total.
    assert Decimal.equal?(payment.amount, allocation.amount)
  end

  test "recent_independent_expenditures and recent_slate_mailer_payments page" do
    ies = LateFilings.recent_independent_expenditures()
    assert ies.total_count == 1

    slate = LateFilings.recent_slate_mailer_payments()
    assert slate.total_count == 2
  end
end
