defmodule Octomocto.Whack do
  @moduledoc """
  Games of Whack: moles come up from the holes of one shared
  board for 45 seconds, and the players whack them. Each game is a
  `Octomocto.Whack.Game` process on one node of the cluster, found by its
  id. A copy of its state is in `Octomocto.Whack.Store`, so the game
  continues on another node when its node stops. Finished fields are saved
  as `Octomocto.Whack.Result` rows.
  """

  import Ecto.Query

  alias Octomocto.GameProcess
  alias Octomocto.Repo
  alias Octomocto.Whack.{Game, Result, Store}

  @list_size 5

  @doc """
  Starts a new game for 1 or 2 players and returns its id. A
  `public` game is in the lists of the settings page (see
  `Octomocto.Lobby`). A game with `creator` false has no creator (see
  `Octomocto.Seats`).
  """
  def create_game(players, public, creator \\ true) when players in 1..2 do
    id = :crypto.strong_rand_bytes(6) |> Base.url_encode64(padding: false)

    {:ok, _pid} =
      DynamicSupervisor.start_child(
        Octomocto.Whack.GameSupervisor,
        {Game, {id, %{players: players, public: public, creator: creator}}}
      )

    id
  end

  def game_exists?(id), do: Store.read(id) != nil

  @doc """
  Adds a player for the calling process, see `Octomocto.Schulte.join/6`.
  The arguments and the errors are the same.
  """
  def join(
        id,
        user_id \\ nil,
        name \\ nil,
        player_id \\ nil,
        guest_id \\ nil,
        from_lobby \\ false
      ) do
    GameProcess.join(
      Game,
      Store,
      Octomocto.Whack.GameSupervisor,
      id,
      user_id,
      name,
      player_id,
      guest_id,
      from_lobby
    )
  end

  @doc "Gives the state of the game to a process that only watches. See `join/6`."
  def watch(id), do: GameProcess.watch(Game, Store, Octomocto.Whack.GameSupervisor, id)

  @doc """
  The player whacks the hole. The `at` is the time of the tap from the
  browser, or nil. See `Octomocto.Whack.Game`.
  """
  def whack(id, player_id, hole, at \\ nil),
    do: GenServer.cast(Game.via(id), {:whack, player_id, hole, at})

  @doc "Starts a new field with zero scores. Only a player can."
  def restart(id, player_id), do: GenServer.cast(Game.via(id), {:restart, player_id})

  @doc """
  Saves one finished field. Each player is a map with `:user_id` (nil for a
  guest), `:guest_id` (see `Octomocto.Guests`) and `:score`.
  """
  def save_results(game_id, settings, _elapsed_ms, players) do
    now = DateTime.utc_now()

    rows =
      Enum.map(players, fn player ->
        %{
          game_id: game_id,
          settings: settings,
          user_id: player.user_id,
          guest_id: Octomocto.Guests.guest_id(player),
          score: player.score,
          inserted_at: now
        }
      end)

    Octomocto.Guests.save(players, now)
    Repo.insert_all(Result, rows)
    Octomocto.Achievements.award(players)
    Octomocto.Locales.broadcast_saved(players)
  end

  @doc """
  Gives the results of the scope's user for the settings: the latest
  results (the newest first, each with all players of its game, the user
  first) and the best result (nil when there are no results).
  """
  def user_results(%{user: user}, settings) do
    user_query =
      from(r in Result, where: r.settings == type(^settings, :map) and r.user_id == ^user.id)

    latest =
      from(r in user_query, order_by: [desc: r.inserted_at], limit: @list_size)
      |> Repo.all()

    players = game_players(Enum.map(latest, & &1.game_id))

    latest =
      Enum.map(latest, fn result ->
        {mine, others} = Enum.split_with(players[result.game_id], &(&1.id == result.id))
        %{result: result, players: mine ++ others}
      end)

    best = from(r in user_query, order_by: ^best_order(), limit: 1) |> Repo.one()
    trend = Octomocto.ResultQueries.trend(user_query, :score)

    %{latest: latest, best: best, trend: trend}
  end

  defp game_players(game_ids) do
    from(r in Result,
      where: r.game_id in ^game_ids,
      order_by: [desc: r.score],
      preload: [:user, :guest]
    )
    |> Repo.all()
    |> Enum.group_by(& &1.game_id)
  end

  @doc """
  Gives the best result of each signed-in user for the settings (the
  highest score first). With `user_ids`, only the results of these users.
  """
  def best_results(settings, user_ids \\ nil) do
    best_of_each_user =
      from(r in Result,
        where: r.settings == type(^settings, :map) and not is_nil(r.user_id),
        distinct: r.user_id,
        order_by: [asc: r.user_id, desc: r.score, asc: r.inserted_at]
      )
      |> Octomocto.ResultQueries.of_users(user_ids)

    from(r in subquery(best_of_each_user),
      order_by: ^best_order(),
      limit: @list_size,
      preload: :user
    )
    |> Repo.all()
  end

  defp best_order, do: [desc: :score, asc: :inserted_at]
end
