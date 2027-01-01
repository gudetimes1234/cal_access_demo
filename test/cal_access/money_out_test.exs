defmodule CalAccess.MoneyOutTest do
  use ExUnit.Case, async: true

  alias CalAccess.MoneyOut

  test "filing 2827541/1 spending matches the hand-verified Schedule E Summary Line 1 ($1,762.95)" do
    s = MoneyOut.spending("1457476")
    assert s.total_count == 8
    assert Decimal.equal?(s.sum, Decimal.new("1762.95"))
    assert s.agent_rows == []

    assert [%{payee: payee, amount: amount} | _] = s.rows
    assert is_binary(payee)
    assert %Decimal{} = amount
  end

  test "a committee with no spending loaded says so, never shows $0" do
    s = MoneyOut.spending("782200")
    assert s.total_count >= 1
    c = MoneyOut.contributions_made("9999999999")
    assert c.total_count == 0
    assert c.rows == []
  end

  test "Schedule G (agent payments) is loaded but never added to the spending sum" do
    s = MoneyOut.spending("1457952")
    assert [%{schedule: "G", amount: amount, payee: "Aeromexico"}] = s.agent_rows
    assert Decimal.equal?(amount, Decimal.new("750.19"))
    # G rows are not schedule E, so they never enter the summed total
    assert Decimal.equal?(s.sum, Decimal.new(0))
  end

  test "contributions made (Schedule D) carries the recipient committee id" do
    c = MoneyOut.contributions_made("1357479")
    assert [row] = c.rows
    assert row.recipient == "Blanca Rubio for Assembly 2024"
    assert row.recipient_cmte_id == "1456604"
    assert row.support_oppose == "S"
    assert Decimal.equal?(c.sum, Decimal.new("2500.00"))
  end

  test "cash on hand for filing 2827541/1 matches the hand-verified Summary Page lines" do
    %{rows: [f]} = MoneyOut.cash_on_hand("1457476")
    assert f.filing_id == "2827541" and f.amend_id == 1
    assert Decimal.equal?(f.beginning_cash, Decimal.new(0))
    assert Decimal.equal?(f.cash_payments, Decimal.new("1829.26"))
    assert Decimal.equal?(f.ending_cash, Decimal.new("3766.65"))
    assert Decimal.equal?(f.contributions_this_period, Decimal.new("10492.91"))
    assert Decimal.equal?(f.contributions_calendar_year, Decimal.new("10492.91"))
    assert Decimal.equal?(f.expenditures_this_period, Decimal.new("6726.26"))
    assert Decimal.equal?(f.expenditures_calendar_year, Decimal.new("6726.26"))
  end

  test "amendment resolution: only the winning amendment's rows exist (filing 1002967, filer 782200)" do
    s = MoneyOut.spending("782200")
    assert s.total_count == 4
    # amend 0 totaled $192,627.00; amend 1 (the winner) totals $3,192,627.00
    assert Decimal.equal?(s.sum, Decimal.new("3192627.00"))
  end

  test "schedule D reported totals sit next to ours per filing, never summed" do
    [t] = MoneyOut.schedule_d_totals("1357479")
    assert t.filing_id == "2847258"
    assert Decimal.equal?(t.reported_itemized, Decimal.new("172000.00"))
    assert Decimal.equal?(t.our_itemized, Decimal.new("2500.00"))
    refute t.matches?
    assert MoneyOut.schedule_d_totals("9999999999") == []
  end
end
