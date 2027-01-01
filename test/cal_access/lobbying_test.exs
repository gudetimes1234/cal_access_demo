defmodule CalAccess.LobbyingTest do
  use ExUnit.Case, async: true

  alias CalAccess.Lobbying

  test "firms rank by what they reported receiving; the other side is shown, never added" do
    %{rows: [acme, solo]} = Lobbying.filers("firm")
    assert acme.name == "Acme Advocacy LLC" and Decimal.equal?(acme.total, Decimal.new("2500.00"))
    assert Decimal.equal?(acme.other_side, Decimal.new("2500.00"))
    assert solo.other_side == nil
  end

  test "a firm page lists each payer with both statements and quarters agreeing" do
    f = Lobbying.filer("firm", "F90001")
    assert length(f.pairs) == 2
    riverside = Enum.find(f.pairs, &(&1.employer_filer_id == "E90002"))
    assert Decimal.equal?(riverside.firm_says, Decimal.new("1000.00"))
    assert Decimal.equal?(riverside.employer_says, Decimal.new("1000.00"))
    assert riverside.agree == 1 and riverside.periods == 1
    [filing] = f.filings
    assert filing.pdf_url =~ "filingid=9000001&amendid=0"
    assert Lobbying.filer("firm", "nope") == nil
  end

  test "summary gives both totals, the match rate and what was left out" do
    s = Lobbying.summary()
    assert Decimal.equal?(s.firm_total, Decimal.new("3500.00"))
    assert Decimal.equal?(s.employer_total, Decimal.new("2500.00"))
    assert s.agree == 1 and s.periods == 4
    assert [%{reason: "period crosses a cycle edge", filings: 1}] = s.excluded
  end
end
