defmodule CalAccess.Paging do
  @moduledoc "Shared paging arithmetic so every section pages the same way."

  @doc "Clamp `page` to 1..total_pages and return the offset to use."
  def page(total_count, page, per_page) when is_integer(total_count) and per_page > 0 do
    total_pages = max(div(total_count + per_page - 1, per_page), 1)
    page = page |> max(1) |> min(total_pages)

    %{
      page: page,
      per_page: per_page,
      total_pages: total_pages,
      offset: (page - 1) * per_page,
      total_count: total_count
    }
  end
end
