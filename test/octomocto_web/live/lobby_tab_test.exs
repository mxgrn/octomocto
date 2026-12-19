defmodule OctomoctoWeb.LobbyTabTest do
  use OctomoctoWeb.ConnCase

  import Phoenix.LiveViewTest

  # The games without a campaign: the New game and Lobby tabs
  @paths ~w(/afterglow /echo /graze /mahjong /nimble-mosaic /overlap /schulte /set /sudoku /whack /pt/echo)

  for path <- @paths do
    test "#{path} shows the settings on the New game tab only", %{conn: conn} do
      {:ok, view, _html} = live(conn, unquote(path))

      assert has_element?(view, "#tab-free[aria-current]")
      assert has_element?(view, "#new-game")
      refute has_element?(view, "#lobby-games")
    end

    test "#{path} shows the ongoing games on the Lobby tab only", %{conn: conn} do
      {:ok, view, _html} = live(conn, unquote(path))

      view |> element("#tab-lobby") |> render_click()

      assert_patch(view, unquote(path) <> "/lobby")
      assert has_element?(view, "#tab-lobby[aria-current]")
      assert has_element?(view, "#lobby-games")
      refute has_element?(view, "#new-game")
    end
  end

  @lobby_paths ~w(/afterglow /echo /graze /mahjong /memory /nimble-mosaic /overlap /schulte /set /sudoku /trains /whack)

  test "each lobby page has a title of its own", %{conn: conn} do
    titles =
      for path <- @lobby_paths do
        {:ok, game_view, _html} = live(conn, path)
        {:ok, lobby_view, _html} = live(conn, path <> "/lobby")

        refute page_title(lobby_view) == page_title(game_view)
        page_title(lobby_view)
      end

    assert titles == Enum.uniq(titles)
  end

  test "the title changes with the tab", %{conn: conn} do
    {:ok, view, _html} = live(conn, "/sudoku")
    game_title = page_title(view)

    view |> element("#tab-lobby") |> render_click()
    refute page_title(view) == game_title

    view |> element("#tab-free") |> render_click()
    assert page_title(view) == game_title
  end

  test "the lobby title is translated", %{conn: conn} do
    {:ok, view, _html} = live(conn, "/pt/echo/lobby")

    refute page_title(view) =~ "Lobby:"
  end
end
