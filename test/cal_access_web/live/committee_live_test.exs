defmodule CalAccessWeb.CommitteeLiveTest do
  use CalAccessWeb.ConnCase, async: true

  import Phoenix.LiveViewTest

  test "search result links to the committee page, which shows the reported total", %{conn: conn} do
    {:ok, view, _} = live(conn, ~p"/")
    render_change(view, "search", %{"q" => "frank nelson"})
    html = render_async(view)
    assert html =~ ~p"/committees/1457476"

    {:ok, overview, _} = live(conn, ~p"/committees/1457476")
    assert has_element?(overview, "#committee-name", "CASTILLO FOR ASSEMBLY 2024")

    # Sorted by date (the table's old default, before sort/filter was
    # added) so this specific row lands on page 1 regardless of amount.
    {:ok, received, _} = live(conn, ~p"/committees/1457476/received?sort=date&dir=desc")
    assert has_element?(received, "#committee-gift-list a[href*='filingid=2827541&amendid=1']")
    # Contributor ID as filed: linked when the state's registry knows it,
    # plain text when it doesn't (fixture rows in priv/sections/05_contributor_ids).
    assert has_element?(received, "#committee-gift-list a[href='/committees/1457476']", "1457476")

    assert has_element?(
             received,
             "#committee-gift-list span[title*='Not a filer ID']",
             "C00401224"
           )

    {:ok, filings, _} = live(conn, ~p"/committees/1457476/filings")
    assert has_element?(filings, "#committee-filings", "10,492.91")
    assert has_element?(filings, "#committee-filing-history", "35")
    assert has_element?(filings, "#committee-filing-history a[href*='/filings/1457476']")
    assert has_element?(filings, "#committee-filings", "3,766.65")

    {:ok, spending, _} = live(conn, ~p"/committees/1457476/spending")
    assert has_element?(spending, "#committee-spending", "1,762.95")

    assert has_element?(
             spending,
             "#committee-spending-list a[href*='filingid=2827541&amendid=1']"
           )

    {:ok, given, _} = live(conn, ~p"/committees/1457476/given")
    assert has_element?(given, "#committee-contributions-made", "No contributions made")
  end

  test "unknown filer renders not-found text, not a crash", %{conn: conn} do
    {:ok, page, _} = live(conn, ~p"/committees/0")
    assert has_element?(page, "#committee-page", "No committee found")
  end

  test "default Money received sort is biggest gift first", %{conn: conn} do
    {:ok, received, html} = live(conn, ~p"/committees/1457476/received")
    assert html =~ "4,897.00"
    [first_row | _] = gift_amounts(received)
    assert first_row == Decimal.new("4897.00")
  end

  test "a URL with sort/dir/type/page query params renders that exact view", %{conn: conn} do
    {:ok, received, _} = live(conn, ~p"/committees/1457476/received?sort=date&dir=asc&type=all")
    dates = gift_dates(received) |> Enum.map(&parse_short_date/1)
    assert dates == Enum.sort(dates, Date)

    {:ok, goods_only, html} =
      live(conn, ~p"/committees/1457476/received?type=goods&sort=amount&dir=desc")

    assert html =~ "Goods and services"
    refute html =~ "Riverside Republican Assembly"
    assert has_element?(goods_only, "#committee-gift-filters a[aria-pressed='true']", "Goods")
  end

  test "clicking a column header link toggles dir via the URL", %{conn: conn} do
    {:ok, received, _} = live(conn, ~p"/committees/1457476/received?sort=amount&dir=desc")

    assert has_element?(
             received,
             ~s{a[href="/committees/1457476/received?sort=amount&dir=asc&type=all&page=1"]}
           )
  end

  test "the type-filter pills never include Loans, and hide any type with no rows", %{
    conn: conn
  } do
    {:ok, received, html} = live(conn, ~p"/committees/1457476/received")
    refute html =~ "Loans"
    assert has_element?(received, "#committee-gift-filters", "All")
    assert has_element?(received, "#committee-gift-filters", "Money")
    assert has_element?(received, "#committee-gift-filters", "Goods and services")
  end

  test "the CSV download link reflects the current sort and filter", %{conn: conn} do
    {:ok, received, _} = live(conn, ~p"/committees/1457476/received?type=goods&sort=date&dir=asc")

    assert has_element?(
             received,
             ~s{#committee-gifts-csv[href="/committees/1457476/received.csv?sort=date&dir=asc&type=goods"]}
           )
  end

  defp gift_amounts(view) do
    view
    |> render()
    |> LazyHTML.from_fragment()
    |> LazyHTML.query("#committee-gift-list tbody tr:not(.ca-row-details) td.ca-amount")
    |> Enum.map(&LazyHTML.text/1)
    |> Enum.map(&(&1 |> String.trim() |> String.replace(~r/[$,]/, "") |> Decimal.new()))
  end

  # "Mar 7, 2023" (plus an optional trailing "*" typo marker) -> ~D[2023-03-07]
  defp parse_short_date(s) do
    [month, day_year] = s |> String.trim() |> String.split(" ", parts: 2)
    [day, year] = day_year |> String.split("\n") |> List.first() |> String.split(", ")
    months = ~w(Jan Feb Mar Apr May Jun Jul Aug Sep Oct Nov Dec)
    month_num = Enum.find_index(months, &(&1 == month)) + 1
    Date.new!(String.to_integer(year), month_num, String.to_integer(String.trim(day)))
  end

  defp gift_dates(view) do
    view
    |> render()
    |> LazyHTML.from_fragment()
    |> LazyHTML.query("#committee-gift-list tbody tr:not(.ca-row-details) td:nth-child(6)")
    |> Enum.map(&LazyHTML.text/1)
    |> Enum.map(&String.trim/1)
  end
end
