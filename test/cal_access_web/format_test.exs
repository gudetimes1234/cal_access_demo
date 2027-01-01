defmodule CalAccessWeb.FormatTest do
  use ExUnit.Case, async: true
  doctest CalAccessWeb.Format

  alias CalAccessWeb.Format

  test "adds commas at every thousands place" do
    assert Format.money(Decimal.new("1119200")) == "$1,119,200.00"
    assert Format.money(Decimal.new("1000")) == "$1,000.00"
    assert Format.money(Decimal.new("250")) == "$250.00"
  end

  test "always shows two decimal places" do
    assert Format.money(Decimal.new("42")) == "$42.00"
    assert Format.money(Decimal.new("42.5")) == "$42.50"
  end

  test "a negative amount keeps its sign before the dollar sign" do
    assert Format.money(Decimal.new("-42.50")) == "-$42.50"
  end

  test "nil renders as zero" do
    assert Format.money(nil) == "$0.00"
  end
end
