defmodule OctomoctoWeb.GamePageComponentsTest do
  use ExUnit.Case, async: true

  import Phoenix.LiveViewTest

  alias OctomoctoWeb.GamePageComponents

  describe "lobby_games/1" do
    test "shows a started game that has no :finished key" do
      game = %{
        id: "abc",
        status: :started,
        players: [%{name: "Ann", away: false, turn: true}]
      }

      html =
        render_component(&GamePageComponents.lobby_games/1,
          games: [game],
          path: fn game -> "/memory/#{game.id}" end,
          icon: [],
          summary: []
        )

      assert html =~ ~s(id="lobby-game-abc")
    end

    test "the Join link of an open game says that the player comes from the lobby" do
      game = %{
        id: "abc",
        status: :open,
        players_needed: 2,
        seats_left: 1,
        players: [%{name: "Ann", away: false}]
      }

      html =
        render_component(&GamePageComponents.lobby_games/1,
          games: [game],
          path: fn game -> "/memory/#{game.id}" end,
          icon: [],
          summary: []
        )

      assert html
             |> LazyHTML.from_fragment()
             |> LazyHTML.query("#join-abc")
             |> LazyHTML.attribute("href") ==
               ["/memory/abc?from=lobby"]
    end

    test "marks the registered players, but not the guests" do
      game = %{
        id: "abc",
        status: :started,
        players: [
          %{name: "Ann", away: false, registered: true},
          %{name: "Bob", away: false, registered: false}
        ]
      }

      html =
        render_component(&GamePageComponents.lobby_games/1,
          games: [game],
          path: fn game -> "/memory/#{game.id}" end,
          icon: [],
          summary: []
        )

      assert html
             |> LazyHTML.from_fragment()
             |> LazyHTML.query("#lobby-game-abc [id$=registered]")
             |> LazyHTML.attribute("id") == ["lobby-game-abc-player-0-registered"]
    end
  end

  # The page of Trains is not a LiveView
  test "lobby_games/1 links to a game of another page with a page load" do
    game = %{
      id: "abc",
      status: :started,
      players: [%{name: "Ann", away: false}]
    }

    link =
      render_component(&GamePageComponents.lobby_games/1,
        games: [game],
        path: fn game -> "/trains/#{game.id}" end,
        icon: [],
        summary: []
      )
      |> LazyHTML.from_fragment()
      |> LazyHTML.query("#watch-abc")

    assert LazyHTML.attribute(link, "href") == ["/trains/abc?watch=1"]
    assert LazyHTML.attribute(link, "data-phx-link") == []
  end

  describe "memory_games/1" do
    test "links to the other memory games" do
      html =
        render_component(&GamePageComponents.memory_games/1,
          id: "more-games",
          game: "afterglow",
          locale: "en"
        )

      assert html
             |> LazyHTML.from_fragment()
             |> LazyHTML.query("#more-games a")
             |> LazyHTML.attribute("href") == ["/memory", "/echo"]
    end
  end
end
