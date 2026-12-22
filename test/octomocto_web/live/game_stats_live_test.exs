defmodule OctomoctoWeb.GameStatsLiveTest do
  use OctomoctoWeb.ConnCase, async: true

  import Phoenix.LiveViewTest
  import Octomocto.AccountsFixtures

  alias Octomocto.Guests.Guest
  alias Octomocto.{Locales, Repo, NimbleMosaic}
  alias Octomocto.NimbleMosaic.Result

  @settings %{"type" => "random", "mode" => "easy", "players" => 1}

  test "shows the players with the most games first, with links to the profiles", %{conn: conn} do
    user = user_fixture()
    guest_id = Ecto.UUID.generate()
    guest = %{user_id: nil, guest_id: guest_id, name: "Brave Otter", score: 90}

    NimbleMosaic.save_results("a", @settings, 1000, [%{user_id: user.id, score: 90}])
    NimbleMosaic.save_results("b", @settings, 1000, [guest])
    NimbleMosaic.save_results("c", @settings, 1000, [guest])

    {:ok, view, _html} = live(conn, ~p"/stats/nimble-mosaic?today=1")

    guest_public_id = Repo.get!(Guest, guest_id).public_id
    assert has_element?(view, ~s|#top-player-1 a[href="/players/#{guest_public_id}"]|)
    assert view |> element("#top-player-1") |> render() =~ "2"
    assert has_element?(view, ~s|#top-player-2 a[href="/players/#{user.public_id}"]|)
  end

  test "marks the registered players, but not the guests", %{conn: conn} do
    guest = %{user_id: nil, guest_id: Ecto.UUID.generate(), name: "Brave Otter", score: 90}

    NimbleMosaic.save_results("a", @settings, 1000, [%{user_id: user_fixture().id, score: 90}])
    NimbleMosaic.save_results("b", @settings, 1000, [guest])
    NimbleMosaic.save_results("c", @settings, 1000, [guest])

    {:ok, view, _html} = live(conn, ~p"/stats/nimble-mosaic?today=1")

    refute has_element?(view, "#top-player-1-registered")
    assert has_element?(view, "#top-player-2-registered")
  end

  test "shows a graph of the games per day of each player", %{conn: conn} do
    user = user_fixture()
    NimbleMosaic.save_results("a", @settings, 1000, [%{user_id: user.id, score: 90}])

    {:ok, view, _html} = live(conn, ~p"/stats/nimble-mosaic?today=1")

    assert has_element?(
             view,
             ~s|#top-player-activity-1[aria-label="1 game in the last 30 days"]|
           )
  end

  test "shows the languages of the players of this game only", %{conn: conn} do
    user = user_fixture()
    Locales.put(user.id, nil, "pt-BR")
    NimbleMosaic.save_results("a", @settings, 1000, [%{user_id: user.id, score: 90}])

    {:ok, view, _html} = live(conn, ~p"/stats/nimble-mosaic?today=1")

    assert has_element?(view, ~s|#stats-language-pt a[href="/stats/languages/pt?today=1"]|)

    assert has_element?(
             view,
             ~s|#stats-language-activity-pt[aria-label="1 game in the last 30 days"]|
           )

    {:ok, view, _html} = live(conn, ~p"/stats/memory?today=1")

    refute has_element?(view, "#stats-language-pt")
  end

  test "does not count the games from before the 30 days before today", %{conn: conn} do
    user = user_fixture()
    NimbleMosaic.save_results("a", @settings, 1000, [%{user_id: user.id, score: 90}])
    Repo.update_all(Result, set: [inserted_at: DateTime.add(DateTime.utc_now(), -31, :day)])

    {:ok, view, _html} = live(conn, ~p"/stats/nimble-mosaic")

    assert has_element?(view, "#top-players-empty")
  end

  test "does not count the games of today until the toggle includes them", %{conn: conn} do
    user = user_fixture()
    NimbleMosaic.save_results("a", @settings, 1000, [%{user_id: user.id, score: 90}])

    {:ok, view, _html} = live(conn, ~p"/stats/nimble-mosaic")

    assert has_element?(view, "#top-players-empty")

    view |> element("#include-today") |> render_click()

    assert_patch(view, ~p"/stats/nimble-mosaic?today=1")
    assert has_element?(view, "#top-player-1")
  end

  test "counts only the games of the 7 days before today on the 7-day tab", %{conn: conn} do
    user = user_fixture()
    NimbleMosaic.save_results("a", @settings, 1000, [%{user_id: user.id, score: 90}])
    Repo.update_all(Result, set: [inserted_at: DateTime.add(DateTime.utc_now(), -8, :day)])

    {:ok, view, _html} = live(conn, ~p"/stats/nimble-mosaic")

    view |> element("#days-7") |> render_click()

    assert_patch(view, ~p"/stats/nimble-mosaic?days=7")
    assert has_element?(view, "#top-players-empty")
    assert has_element?(view, ~s|#game-stats-back[href="/stats?days=7"]|)
  end

  test "keeps the toggle in the link back to the stats page", %{conn: conn} do
    {:ok, view, _html} = live(conn, ~p"/stats/memory?today=1")

    assert has_element?(view, ~s|#game-stats-back[href="/stats?today=1"]|)
  end

  test "shows an empty list for a game without results", %{conn: conn} do
    {:ok, view, _html} = live(conn, ~p"/stats/memory")

    assert has_element?(view, "#top-players-empty")
  end

  test "gives 404 for an unknown game", %{conn: conn} do
    assert_error_sent 404, fn -> get(conn, ~p"/stats/unknown") end
  end

  test "the stats page links each game to its stats page", %{conn: conn} do
    {:ok, view, _html} = live(conn, ~p"/stats")

    assert has_element?(view, ~s|#stats-memory a[href="/stats/memory"]|)
  end
end
