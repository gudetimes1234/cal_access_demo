defmodule CalAccess.FilerRegistryTest do
  use ExUnit.Case, async: true
  alias CalAccess.FilerRegistry

  test "a legacy xref id resolves to the canonical filer" do
    assert FilerRegistry.resolve("741436") == "1018337"
    assert FilerRegistry.name("741436") == "Dairy Institute of California PAC"
  end

  test "a canonical id resolves to itself" do
    assert FilerRegistry.resolve("1457476") == "1457476"
    assert FilerRegistry.name("1457476") == "CASTILLO FOR ASSEMBLY 2024; LETICIA"
  end

  test "an unknown id has no name, not a blank one" do
    assert FilerRegistry.name("0") == nil
  end

  test "name search can be limited to a filer type" do
    {:ok, %{rows: all}} = FilerRegistry.search("castillo")
    assert length(all) == 2
    {:ok, %{rows: [c]}} = FilerRegistry.search("castillo", types: ["CANDIDATE/OFFICEHOLDER"])
    assert c.display_name == "LETICIA CASTILLO"
  end
end
