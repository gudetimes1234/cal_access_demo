defmodule CalAccess.PagingTest do
  use ExUnit.Case, async: true

  test "clamps the page and computes the offset" do
    assert %{page: 1, total_pages: 1, offset: 0} = CalAccess.Paging.page(0, 5, 50)
    assert %{page: 3, total_pages: 3, offset: 100} = CalAccess.Paging.page(101, 9, 50)
    assert %{page: 1, offset: 0} = CalAccess.Paging.page(101, -2, 50)
  end
end
