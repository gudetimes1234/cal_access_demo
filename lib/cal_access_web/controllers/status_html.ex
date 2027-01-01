defmodule CalAccessWeb.StatusHTML do
  use CalAccessWeb, :html

  embed_templates "status_html/*"

  def status_label(status), do: CalAccess.Parity.label(status)

  def slug(text) do
    text
    |> String.downcase()
    |> String.replace(~r/[^a-z0-9]+/, "-")
    |> String.trim("-")
  end
end
