defmodule OctomoctoWeb.SudokuControllerTest do
  use OctomoctoWeb.ConnCase

  test "GET /de/sudoku/:id gives German texts and German links to the game", %{conn: conn} do
    id = OctomoctoWeb.SudokuLive.create_default_game(2, false)

    document = conn |> get(~p"/de/sudoku/#{id}") |> html_response(200) |> LazyHTML.from_document()
    node = LazyHTML.query(document, "#sudoku-main")

    assert [texts] = LazyHTML.attribute(node, "data-texts")
    assert Jason.decode!(texts)["Solved!"] == "Gelöst!"

    assert LazyHTML.attribute(node, "data-change-settings-url") == [~p"/de/sudoku?match=#{id}"]
  end

  test "GET /de/sudoku/:id goes back to /de/sudoku for an unknown game", %{conn: conn} do
    assert redirected_to(get(conn, ~p"/de/sudoku/unknown")) == ~p"/de/sudoku"
  end
end
