defmodule CalAccessWeb.CandidateLiveTest do
  use CalAccessWeb.ConnCase, async: true

  import Phoenix.LiveViewTest

  test "search finds the candidate and links to their page", %{conn: conn} do
    {:ok, view, _} = live(conn, ~p"/candidates")
    html = render_change(view, "search", %{"q" => "castillo"})
    assert html =~ ~p"/candidates/1445896"

    {:ok, page, _} = live(conn, ~p"/candidates/1445896")
    assert has_element?(page, "#candidate-name", "LETICIA CASTILLO")
    assert has_element?(page, "#candidate-attrs", "ASSEMBLY")
    assert has_element?(page, "#candidate-committees a[href='/committees/1457476']")
    assert has_element?(page, "#candidate-committees", "10,700.67")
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
end
