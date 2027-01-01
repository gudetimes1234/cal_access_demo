defmodule CalAccessWeb.BrowseLiveTest do
  use CalAccessWeb.ConnCase, async: true
  import Phoenix.LiveViewTest

  test "home page shows the lists with no typing, fights first", %{conn: conn} do
    {:ok, page, html} = live(conn, "/")
    assert html =~ "Who funds California politics?"
    assert html =~ "Loading the lists"
    html = render_async(page)
    assert html =~ "itemized gifts we loaded, 2023-2024"
    assert has_element?(page, "#home-fights a[href='/measures/P%7C36']", "Prop 36")
    assert has_element?(page, "#home-fights", "1 committee")
    refute render(page) =~ "1 committees"
    assert has_element?(page, "#home-top-donors a", "Katalin Antal")
    assert has_element?(page, "#home-top-committees a", "CASTILLO FOR ASSEMBLY 2024; LETICIA")
    assert has_element?(page, "#home-biggest-gifts", "$4,897.00")
    assert has_element?(page, "#home-surprise a", "Surprise me")
  end

  test "donor list sorts and pages through the URL", %{conn: conn} do
    {:ok, page, _html} = live(conn, "/donors?sort=name")
    assert has_element?(page, "#browse-table td a", "Katalin Antal")
    assert has_element?(page, "#browse-sort a.font-semibold", "name")
    refute has_element?(page, "#browse-paging a", "Next")
  end

  test "donor list filtered by city says so and offers clear", %{conn: conn} do
    {:ok, page, _} = live(conn, "/donors?city=Riverside")
    assert has_element?(page, "#browse-filter strong", "Riverside")
    assert has_element?(page, "#browse-filter a", "clear")
  end

  test "donor page groups by recipient and links the committee", %{conn: conn} do
    id = CalAccess.Explore.donor_group_id("Antal", "Katalin", "Riverside", "None")
    {:ok, page, html} = live(conn, "/donors/#{id}")
    assert html =~ "Katalin Antal"
    assert has_element?(page, "#donor-recipients a[href='/committees/1457476']")
    assert has_element?(page, "#donor-total", "$4,897.00")
  end

  test "unknown donor id says no donor found, never a blank page", %{conn: conn} do
    {:ok, _page, html} = live(conn, "/donors/999999999")
    assert html =~ "No donor found"
  end

  test "employers page lists placeholders separately", %{conn: conn} do
    {:ok, page, _} = live(conn, "/employers")
    assert has_element?(page, "#browse-placeholders", "Retired")
    refute has_element?(page, "#browse-table", "Retired")
  end

  test "surprise redirects to a committee", %{conn: conn} do
    conn = get(conn, "/surprise")
    assert redirected_to(conn) =~ ~r{^/committees/\d+$}
  end
end
