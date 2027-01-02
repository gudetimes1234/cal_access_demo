defmodule CalAccessWeb.CandidateLiveTest do
  use CalAccessWeb.ConnCase, async: true

  import Phoenix.LiveViewTest

  test "search finds the candidate and links to their page", %{conn: conn} do
    {:ok, view, _} = live(conn, ~p"/candidates")
    html = render_change(view, "search", %{"q" => "castillo"})
    assert html =~ ~p"/candidates/1445896"

    {:ok, page, _} = live(conn, ~p"/candidates/1445896")
    assert has_element?(page, "#candidate-name", "LETICIA CASTILLO")
    assert has_element?(page, "#candidate-attrs", "Assembly")
    assert has_element?(page, "#candidate-committees a[href='/committees/1457476']")
    assert has_element?(page, "#candidate-committees", "10,700.67")
    assert has_element?(page, "#candidate-committees", "1,762.95")
    assert has_element?(page, "#candidate-committees", "3,766.65")
    refute has_element?(page, "#candidate-other-names")
    refute has_element?(page, "#candidate-same-name")
  end

  test "other names on file and shared names are shown, never merged", %{conn: conn} do
    {:ok, page, _} = live(conn, ~p"/candidates/1325100")
    assert has_element?(page, "#candidate-name", "ANNA ESPANA")
    assert has_element?(page, "#candidate-other-names", "ANA ESPANA")
    assert has_element?(page, "#candidate-other-names", "ANA L. ESPANA")

    {:ok, page, _} = live(conn, ~p"/candidates/1004722")
    assert has_element?(page, "#candidate-same-name", "ADDIE MILLER")
    assert has_element?(page, "#candidate-same-name a[href='/candidates/1005553']")
  end

  test "a candidate with no committee says so, not a zero pretending to know", %{conn: conn} do
    {:ok, page, _} = live(conn, ~p"/candidates/1000001")
    assert has_element?(page, "#candidate-committees", "No committee link found")
  end

  test "unknown filer renders not-found text, not a crash", %{conn: conn} do
    {:ok, page, _} = live(conn, ~p"/candidates/0")
    assert has_element?(page, "#candidate-page", "No candidate found")
  end

  test "the committee page links back to its controlling candidate", %{conn: conn} do
    {:ok, page, _} = live(conn, ~p"/committees/1457476")
    assert has_element?(page, "#committee-controlling-candidate a[href='/candidates/1445896']")
  end

  test "committee status comes from the committee's own filer status, not candidate_links.active",
       %{conn: conn} do
    {:ok, page, _} = live(conn, ~p"/candidates/1261661")

    assert has_element?(page, "#candidate-committees", "Closed Mar 22, 2006")
    assert has_element?(page, "#candidate-committees", "No reports for 2023 to 2024")
    refute has_element?(page, "#candidate-committees", "session 2005")
    refute has_element?(page, "#candidate-committees", "$0.00")
  end

  test "a candidate's race history is built from Form 501, newest first, and the line under the name uses it",
       %{conn: conn} do
    {:ok, page, _} = live(conn, ~p"/candidates/1261661")
    assert has_element?(page, "#candidate-attrs", "Lieutenant Governor · 2026 primary")

    {:ok, page, _} = live(conn, ~p"/candidates/1445896")
    html = render(page)

    assert html =~ "Assembly · 2026 primary"
    assert html =~ "District 58"
    assert has_element?(page, "#candidate-races tr", "Accepted")
    assert has_element?(page, "#candidate-races", "Declined")

    accepted_count =
      html
      |> String.split("Accepted")
      |> length()
      |> Kernel.-(1)

    assert accepted_count == 2
  end

  test "Ting's page lists all four committees in the fixture, including both Assessor filer ids, all closed",
       %{conn: conn} do
    {:ok, page, _} = live(conn, ~p"/candidates/1343138")

    assert has_element?(page, "#candidate-committees a[href='/committees/1393484']")
    assert has_element?(page, "#candidate-committees a[href='/committees/1278393']")
    assert has_element?(page, "#candidate-committees a[href='/committees/1316861']")
    assert has_element?(page, "#candidate-committees a[href='/committees/1444108']")

    html = render(page)
    assert html =~ "Closed Mar 26, 2019"
    assert html =~ "Closed Dec 23, 2013"
    assert html =~ "Closed Sep 11, 2026"
  end

  test "committee 1457476 shows cash on hand as of the reporting period's end", %{conn: conn} do
    {:ok, page, _} = live(conn, ~p"/committees/1457476")
    assert has_element?(page, "#committee-page", "as of Jun 30, 2023")
  end
end
