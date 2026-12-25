defmodule Octomocto.Lobby do
  @moduledoc """
  The list of public games on the settings page of each kind of game: the
  open games that wait for players, and the ongoing games that have
  started.

  A game module gives the row of a game in the lists with `lobby_entry/1`,
  or nil when the game is in no list. Only a public game can be in a list.
  After each change, such a game sends its new row with `broadcast/3`, and
  a page updates its rows with `put_entry/3`. The row is in the message,
  because the copy of the store on the node of a page can be older than the
  message. The game module is in the message too, so that the front page
  knows the kind of game of each row.

  A row is a map with:

    * `:id` - the id of the game,
    * `:status` - `:open` or `:ongoing`,
    * `:settings` - the settings of the game, different for each kind of
      game,
    * `:players_needed` - the number of players of the game,
    * `:players` - the players in the order of the game, see `player/1`,
    * `:created_at` - the time when the game was made,
    * `:seats_left` - for an open game,
    * `:started_at` and `:finished` - for an ongoing game. The
      `:started_at` is the start of the current field (or round).

  The lobby also counts the processes that only watch each game (see
  `watch/3`). A page gets a `%Phoenix.Socket.Broadcast{event:
  "presence_diff"}` message when a watcher comes or leaves, and reads the
  new counts with `watchers/1`.
  """

  alias Octomocto.Lobby.Watchers

  @ongoing_size 10

  def topic(game), do: game.lobby_topic()

  def subscribe(game) do
    Phoenix.PubSub.subscribe(Octomocto.PubSub, topic(game))
    subscribe_watchers(game)
  end

  @doc "Subscribes only to the changes of the watchers of the games of the `game` module."
  def subscribe_watchers(game),
    do: Phoenix.PubSub.subscribe(Octomocto.PubSub, watchers_topic(game))

  @doc """
  Adds the calling process to the watchers of the game `id` when `watching`
  is true, else removes it. A watcher is removed when its process stops.
  """
  def watch(game, id, true), do: Watchers.track(self(), watchers_topic(game), id, %{})
  def watch(game, id, false), do: Watchers.untrack(self(), watchers_topic(game), id)

  @doc """
  The number of watchers of each game of the `game` module, by the game id.
  A game with no watchers is not in the map.
  """
  def watchers(game) do
    Map.new(Watchers.list(watchers_topic(game)), fn {id, %{metas: metas}} ->
      {id, length(metas)}
    end)
  end

  @doc "The number of watchers of the game `id`."
  def watcher_count(game, id) do
    case Watchers.get_by_key(watchers_topic(game), id) do
      %{metas: metas} -> length(metas)
      [] -> 0
    end
  end

  defp watchers_topic(game), do: "watchers:" <> topic(game)

  @doc "Sends the new row of a game. The `entry` is nil when the game is in no list."
  def broadcast(game, id, entry) do
    Phoenix.PubSub.broadcast(Octomocto.PubSub, topic(game), {:lobby_changed, game, id, entry})
  end

  @doc """
  The row of a player. The `:name` is nil for a player that is known by the
  color, `:registered` is false for a guest, and `:away` is true during the
  grace time. A game can add more, such as `:score` and
  `:turn` (true for the player of the turn).
  """
  def player(player) do
    %{
      name: player.name,
      # A seat from older code can have no `:public_id` or `:user_id`
      public_id: Map.get(player, :public_id),
      registered: Map.get(player, :user_id) != nil,
      color_name: player.color_name,
      away: player.left != nil
    }
  end

  @doc "The rows of all games of the `game` module in its `store`."
  def entries(game, store) do
    store.all()
    # The game of a node that stopped is in the store until a player joins
    # it again. Nobody plays in it.
    |> Enum.filter(&GenServer.whereis(game.via(&1.id)))
    |> Enum.map(&game.lobby_entry/1)
    |> Enum.reject(&is_nil/1)
  end

  @doc "Puts the new row of one game in the rows. The `entry` is nil when the game is in no list."
  def put_entry(entries, id, entry) do
    entries |> Enum.reject(&(&1.id == id)) |> Enum.concat(List.wrap(entry))
  end

  @doc """
  The public games in one list. First the open games, with the fewest free
  seats first, and the newest game first when the free seats are the same.
  Then the #{@ongoing_size} games with the newest fields that have started,
  the newest game first. A finished game is between rounds: its players
  can start it again. It stays in its place, so that a row does not move
  when a round ends or starts again.
  """
  def games(entries) do
    {open, started} = Enum.split_with(entries, &(&1.status == :open))

    started =
      started
      |> Enum.sort_by(& &1.started_at, :desc)
      |> Enum.take(@ongoing_size)
      |> Enum.sort_by(&created_at/1, :desc)

    Enum.sort_by(open, &{&1.seats_left, -created_at(&1)}) ++ started
  end

  # A row from a node with older code can have no `:created_at`
  defp created_at(entry), do: Map.get(entry, :created_at, 0)
end
