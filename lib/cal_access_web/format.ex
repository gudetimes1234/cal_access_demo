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

  @doc "\"1 committee\", \"2 committees\". Regular plurals only."
  def plural(1, noun), do: "1 #{noun}"
  def plural(n, noun), do: "#{count(n)} #{noun}s"

  @doc "A count with thousands separators: 47,446."
  def count(n) when is_integer(n) and n < 0, do: "-" <> count(-n)
  def count(n) when is_integer(n), do: group_thousands(Integer.to_string(n))
  def count(other), do: to_string(other)

  @doc """
  Cuts a very long committee name for lists (full name stays on its own
  page and in the title attribute). 90 characters, at a word boundary.
  """
  def shorten(nil), do: nil
  def shorten(name) when byte_size(name) <= 90, do: name

  def shorten(name) do
    cut = String.slice(name, 0, 90)

    case String.split(cut, ~r/\s+/) do
      [_] -> cut <> "…"
      words -> (words |> Enum.drop(-1) |> Enum.join(" ")) <> "…"
    end
  end

  @months ~w(Jan Feb Mar Apr May Jun Jul Aug Sep Oct Nov Dec)

  @doc """
  Formats an ISO date string as `"Dec 31, 2024"`. Passed through unchanged
  if it isn't a valid date (never raises on a typo date kept for display).

      iex> CalAccessWeb.Format.short_date("2024-12-31")
      "Dec 31, 2024"
      iex> CalAccessWeb.Format.short_date(nil)
      nil
  """
  def short_date(nil), do: nil

  def short_date(iso) do
    case Date.from_iso8601(iso) do
      {:ok, d} -> "#{Enum.at(@months, d.month - 1)} #{d.day}, #{d.year}"
      _ -> iso
    end
  end

  @doc """
  Joins a list of values for display, dropping blanks and exact repeats
  (so `["Retired", "Retired"]` shows once, not "Retired, Retired").

      iex> CalAccessWeb.Format.clean_join(["Retired", "Retired"])
      "Retired"
      iex> CalAccessWeb.Format.clean_join([nil, "Teacher"])
      "Teacher"
  """
  def clean_join(values) do
    values |> Enum.filter(& &1) |> Enum.uniq() |> Enum.join(", ")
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
