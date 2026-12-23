defmodule OctomoctoWeb.GrazeControllerTest do
  use OctomoctoWeb.ConnCase

  alias Octomocto.Graze

  test "GET /graze/:id has the mount node for the game", %{conn: conn} do
    id = Graze.create_game(false, 2, false)
    conn = get(conn, ~p"/graze/#{id}")

    document = LazyHTML.from_document(html_response(conn, 200))

    assert LazyHTML.query(document, "#graze-main[data-game-id='#{id}']") |> Enum.count() == 1
  end

  test "GET /graze/:id loads only the Elm code of Graze", %{conn: conn} do
    id = Graze.create_game(false, 2, false)
    conn = get(conn, ~p"/graze/#{id}")

    document = LazyHTML.from_document(html_response(conn, 200))

    assert document |> LazyHTML.query("script[src*='/elm']") |> LazyHTML.attribute("src") ==
             ["/assets/js/elm/Graze.js"]
  end

  test "GET /graze/:id goes back to /graze for an unknown game", %{conn: conn} do
    conn = get(conn, ~p"/graze/unknown")

    assert redirected_to(conn) == ~p"/graze"
  end

  test "GET /ru/graze/:id gives Russian texts, plural forms and links to the game", %{conn: conn} do
    id = Graze.create_game(false, 2, false)

    document = conn |> get(~p"/ru/graze/#{id}") |> html_response(200) |> LazyHTML.from_document()
    node = LazyHTML.query(document, "#graze-main")

    assert [texts] = LazyHTML.attribute(node, "data-texts")
    assert Jason.decode!(texts)["Play again"] == "Сыграть ещё"

    assert [plurals] = LazyHTML.attribute(node, "data-plurals")

    assert Jason.decode!(plurals)["{count} points"] ==
             ["{count} очко", "{count} очка", "{count} очков"]

    assert LazyHTML.attribute(node, "data-index-url") == [~p"/ru/graze"]
  end

  test "GET /ru/graze/:id goes back to /ru/graze for an unknown game", %{conn: conn} do
    assert redirected_to(get(conn, ~p"/ru/graze/unknown")) == ~p"/ru/graze"
  end
end
