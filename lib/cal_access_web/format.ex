defmodule CalAccessWeb.Format do
  @moduledoc """
  Shared display formatting. Money only changes how a `Decimal` is
  printed -- never how it is computed, summed or compared.
  """

  @doc """
  Formats a `Decimal` (or `nil`) as `"$1,119,200.00"`: a dollar sign,
  thousands separators, always two decimal places, a leading `-` for a
  negative amount.

      iex> CalAccessWeb.Format.money(Decimal.new("1119200"))
      "$1,119,200.00"
      iex> CalAccessWeb.Format.money(Decimal.new("-42.5"))
      "-$42.50"
      iex> CalAccessWeb.Format.money(nil)
      "$0.00"
  """
  def money(nil), do: "$0.00"

  def money(%Decimal{} = d) do
    sign = if Decimal.negative?(d), do: "-", else: ""

    {whole, frac} =
      d
      |> Decimal.abs()
      |> Decimal.round(2)
      |> Decimal.to_string(:normal)
      |> String.split(".")
      |> case do
        [w, f] -> {w, String.pad_trailing(f, 2, "0")}
        [w] -> {w, "00"}
      end

    sign <> "$" <> group_thousands(whole) <> "." <> frac
  end

  defp group_thousands(whole) do
    whole
    |> String.reverse()
    |> String.codepoints()
    |> Enum.chunk_every(3)
    |> Enum.map(&Enum.join/1)
    |> Enum.join(",")
    |> String.reverse()
  end
end
