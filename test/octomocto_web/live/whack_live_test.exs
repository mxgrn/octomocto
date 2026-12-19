defmodule OctomoctoWeb.WhackLiveTest do
  use OctomoctoWeb.ConnCase

  import Octomocto.GameHelpers

  test "the page in German has German texts and its own canonical link", %{conn: conn} do
    document = conn |> get(~p"/de/whack") |> html_response(200) |> LazyHTML.from_document()

    assert LazyHTML.text(LazyHTML.query(document, "title")) =~ "Hau den Maulwurf"

    assert LazyHTML.query(document, ~s|link[rel="canonical"]|) |> LazyHTML.attribute("href") ==
             [url(~p"/de/whack")]
  end

  test "the game page in German gives German texts to the game", %{conn: conn} do
    id = "game-#{System.unique_integer([:positive])}"
    start_supervised!(whack_game(id))

    document = conn |> get(~p"/de/whack/#{id}") |> html_response(200) |> LazyHTML.from_document()
    [texts] = LazyHTML.query(document, "#whack-main") |> LazyHTML.attribute("data-texts")

    assert Jason.decode!(texts)["Time's up!"] == "Zeit um!"
  end

  test "the settings page is open to search engines", %{conn: conn} do
    document = conn |> get(~p"/whack") |> html_response(200) |> LazyHTML.from_document()

    assert Enum.empty?(LazyHTML.query(document, ~s|meta[name="robots"]|))
  end
end
