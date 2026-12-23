defmodule OctomoctoWeb.GrazeLiveTest do
  use OctomoctoWeb.ConnCase

  import Phoenix.LiveViewTest

  alias Octomocto.Graze

  test "selects one player without perks in a public game", %{conn: conn} do
    {:ok, view, _html} = live(conn, ~p"/graze")

    assert has_element?(view, "#players-1[aria-current]")
    assert has_element?(view, "#perks-off[aria-current]")
    assert has_element?(view, "#visibility-public[aria-current]")
  end

  test "shows the best score of the selected settings", %{conn: conn} do
    user = Octomocto.AccountsFixtures.user_fixture()
    settings = %{"players" => 2, "perks" => true}

    Graze.save_results("a", settings, 0, [%{user_id: user.id, score: 17, survived_ms: 1}])

    {:ok, view, _html} = live(conn, ~p"/graze?players=2&perks=on")
    assert view |> element("#best-results li") |> render() =~ "17"

    {:ok, view, _html} = live(conn, ~p"/graze?players=2&perks=off")
    refute has_element?(view, "#best-results li", "17")
  end

  test "new game starts a game with the settings and opens its page", %{conn: conn} do
    {:ok, view, _html} = live(conn, ~p"/graze?players=3&perks=on")

    {:error, {:redirect, %{to: "/graze/" <> id}}} =
      view |> element("#new-game") |> render_click()

    assert {:ok, _player_id, %{players_needed: 3}} = Graze.join(id)
    assert %{perks: true} = Octomocto.Graze.Store.read(id)
  end

  test "the page in German has German texts and its own canonical link", %{conn: conn} do
    document = conn |> get(~p"/de/graze") |> html_response(200) |> LazyHTML.from_document()

    assert LazyHTML.text(LazyHTML.query(document, "title")) =~ "Freunden"

    assert LazyHTML.query(document, ~s|link[rel="canonical"]|) |> LazyHTML.attribute("href") ==
             [url(~p"/de/graze")]
  end

  test "new game on the page in German opens the game in German", %{conn: conn} do
    {:ok, view, _html} = live(conn, ~p"/de/graze")

    assert {:error, {:redirect, %{to: "/de/graze/" <> _id}}} =
             view |> element("#new-game") |> render_click()
  end
end
