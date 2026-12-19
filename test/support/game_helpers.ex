defmodule Octomocto.GameHelpers do
  @moduledoc """
  Child specs of games for `start_supervised!/1` in tests. Each game is
  private and for one player. The games start without the countdown, and
  remove a player at once when its process stops, unless the config says
  otherwise.
  """

  @defaults %{players: 1, public: false, countdown_ms: 0, rejoin_grace_ms: 0}

  @doc "A Nimble Mosaic game with a random layout in the easy mode."
  def nimble_mosaic_game(id, config \\ []),
    do: game(Octomocto.NimbleMosaic.Game, id, %{layout: :random, mode: :easy}, config)

  @doc "A Schulte game with a 5 × 5 grid without marks."
  def schulte_game(id, config \\ []),
    do: game(Octomocto.Schulte.Game, id, %{size: 5, marks: false}, config)

  @doc "A Graze game without perks."
  def graze_game(id, config \\ []), do: game(Octomocto.Graze.Game, id, %{perks: false}, config)

  @doc "A Whack game."
  def whack_game(id, config \\ []), do: game(Octomocto.Whack.Game, id, %{}, config)

  @doc "A sudoku game with an easy puzzle."
  def sudoku_game(id, config \\ []),
    do: game(Octomocto.Sudoku.Game, id, %{difficulty: "easy"}, config)

  @doc "A Set game in the easy mode (27 cards)."
  def set_game(id, config \\ []), do: game(Octomocto.SetGame.Game, id, %{mode: "easy"}, config)

  def mahjong_game(id, config \\ []), do: game(Octomocto.Mahjong.Game, id, %{}, config)

  def overlap_game(id, config \\ []), do: game(Octomocto.Overlap.Game, id, %{}, config)

  @doc "An Echo game with 4 pads."
  def echo_game(id, config \\ []), do: game(Octomocto.Echo.Game, id, %{pads: 4}, config)

  @doc "An Afterglow game with turns for 2 players on a 4 × 4 grid."
  def afterglow_turns_game(id, config \\ []),
    do: game(Octomocto.Afterglow.TurnGame, id, %{players: 2, size: 4}, config)

  @doc "A Memory game of pairs with the smallest field."
  def memory_game(id, config \\ []),
    do: game(Octomocto.Memory.Game, id, %{theme: "monsters", set: 2, cards: 16}, config)

  @doc "A Trains game with 4 switches."
  def trains_game(id, config \\ []),
    do:
      game(
        Octomocto.Trains.Game,
        id,
        %{switch_count: 4, trains_per_house: 1, pace: "easy"},
        config
      )

  defp game(module, id, settings, config) do
    {module, {id, @defaults |> Map.merge(settings) |> Map.merge(Map.new(config))}}
  end
end
