defmodule OctomoctoWeb.SudokuLiveTest do
  use OctomoctoWeb.ConnCase, async: true

  import Phoenix.LiveViewTest

  test "the page in German has German texts and its own canonical link", %{conn: conn} do
    document = conn |> get(~p"/de/sudoku") |> html_response(200) |> LazyHTML.from_document()

    assert LazyHTML.text(LazyHTML.query(document, "title")) =~ "Freunden"

    assert LazyHTML.query(document, ~s|link[rel="canonical"]|) |> LazyHTML.attribute("href") ==
             [url(~p"/de/sudoku")]
  end

  test "new game on the page in German opens the game in German", %{conn: conn} do
    {:ok, view, _html} = live(conn, ~p"/de/sudoku")

    assert {:error, {:redirect, %{to: "/de/sudoku/" <> _id}}} =
             view |> element("#new-game") |> render_click()
  end
end
