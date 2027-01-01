defmodule CalAccess.AdvancedSearchTest do
  use ExUnit.Case, async: true

  alias CalAccess.AdvancedSearch

  test "employer and recipient text go through the index; largest first" do
    assert {:ok, r} =
             AdvancedSearch.search(%{"employer" => "self employed", "recipient" => "castillo"})

    assert r.rows != []
    amounts = Enum.map(r.rows, & &1.amount)
    assert amounts == Enum.sort(amounts, {:desc, Decimal})
    assert Enum.all?(r.rows, &String.contains?(String.downcase(&1.recipient), "castillo"))
  end

  test "amount and date ranges alone work, and the typo flag travels" do
    assert {:ok, r} = AdvancedSearch.search(%{"amount_min" => "1,500", "date_to" => "2022-12-31"})
    assert Enum.any?(r.rows, &(&1.filing_id == "2894784" and &1.date_may_be_typo))
  end

  test "empty and too-short requests are refused, not run" do
    assert AdvancedSearch.search(%{}) == {:error, :empty}
    assert AdvancedSearch.search(%{"employer" => "LA"}) == {:error, {:too_short, :employer}}
    assert {:ok, r} = AdvancedSearch.search(%{"city" => "upland"})
    assert Enum.all?(r.rows, &(String.downcase(&1.city) == "upland")) and r.rows != []
  end
end
