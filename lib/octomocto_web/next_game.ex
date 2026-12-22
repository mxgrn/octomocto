defmodule OctomoctoWeb.NextGame do
  @moduledoc """
  The game that the end screen of a game invites the players to play next
  ("Or try …" or "Or play …"). All browsers of a game get the same next
  game, so that the players can go on together.

  A game picks its next game when it ends, from the games that its players
  played (see `Octomocto.NextPick`), and its browsers get the pick in the
  state of the game. The page of a game has all games for that
  (`games_json/1`), and one game for a result with no pick (`pick/2`).

  In a game with 2 or more players, a player can start the next game for
  all players (`start/2`): the game process creates the next game in the
  default settings, for the number of players in the game and with the same
  visibility. The channels of the players push its id as a `"next_game"`
  event, and the browsers go to it. A browser that only watches stays.

  A game process gives the next game with a `{:next_game, player_id, page}`
  call, see `Octomocto.GameProcess.next_game/3`.
  """
  alias Octomocto.NextPick
  alias OctomoctoWeb.{EnterGame, GameIcons, HomeLive, Locale}

  @doc """
  The next game after the game `game_id` of the `kind` (an id in
  `HomeLive.games/0`), for a result with no pick of the game. It is one of
  the games that take the players of the game.
  """
  def pick(kind, game_id) do
    players = players_needed(kind, game_id)
    games = Enum.filter(HomeLive.games(), &(&1.id != kind and NextPick.takes?(&1.id, players)))
    Enum.at(games, :erlang.phash2(game_id, length(games)))
  end

  # A single-player game of Afterglow is not in the store of its kind
  defp players_needed(kind, game_id) do
    {_game, store, _page} = HomeLive.lobby_modules(kind)

    case store.read(game_id) do
      %{needed: needed} -> needed
      _state -> 1
    end
  end

  @doc """
  All games as JSON, by id, for the page of a game in the language: the
  name, the path and the image of each game. The browser shows the game
  that the finished game picked. A game page that is a LiveView also gets
  which pages open without a page load (see `OctomoctoWeb.EnterGame`): the
  settings (`live`) and the page of a game (`live_game`).
  """
  def games_json(locale \\ "en") do
    HomeLive.games()
    |> Map.new(fn game ->
      path = Locale.game_path(locale, game)

      {game.id,
       %{
         name: game.name,
         path: path,
         icon: GameIcons.data_url(game.id),
         live: EnterGame.live_from?(locale, path),
         live_game: EnterGame.live_from?(locale, path <> "/id")
       }}
    end)
    |> Jason.encode!()
  end

  @doc """
  Starts the next game for all players of the game of the channel socket.
  The `opts` are the opts of `OctomoctoWeb.GameChannel`.
  """
  def start(socket, opts) do
    %{game_id: game_id, player_id: player_id} = socket.assigns
    page = HomeLive.settings_page(next_kind(opts[:kind], game_id))

    if id = GenServer.call(opts[:game].via(game_id), {:next_game, player_id, page}) do
      Phoenix.PubSub.broadcast(Octomocto.PubSub, opts[:game].topic(game_id), {:next_game, id})
    end
  catch
    # The game stopped. The player can click again after the rejoin.
    :exit, _reason -> nil
  end

  # The pick of the finished game, or the game of the page when it has none
  defp next_kind(kind, game_id) do
    {_game, store, _page} = HomeLive.lobby_modules(kind)

    case store.read(game_id) do
      %{next_pick: %{game: next}} -> next
      _state -> pick(kind, game_id).id
    end
  end
end
