defmodule OctomoctoWeb.NextGameTest do
  use ExUnit.Case, async: true

  alias OctomoctoWeb.HomeLive

  test "each game can start as the next game of 2 players" do
    for game <- HomeLive.games() do
      assert is_binary(HomeLive.settings_page(game.id).create_default_game(2, false))
    end
  end
end
