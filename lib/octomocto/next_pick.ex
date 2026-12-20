defmodule Octomocto.NextPick do
  @days 30

  @moduledoc """
  The game that the result screen of a finished game invites its players to
  play next. A player "played" a game when the player has a saved result in
  it. The game of the players is never the pick.

  A single player gets a game that is new for the player (`new` is true,
  the screen says "Or try"). A player who played all games gets the game
  that the player played most in the last #{@days} days ("Or play").

  The players of a game with more players get one game, so that they can
  go on together (`new` is always false). It is one of the games that take
  all of them: the game that is new for the most players. When no game is
  new for a player, it is the game that these players played most in the
  last #{@days} days.

  When more than one game fits, the `seed` (the id of the game) chooses
  one. Thus a game gives the same pick again while its players do not
  play other games.

  A game process puts the pick into its state when a field ends with all
  players still in the game (`put/2`; Trains does it when a round starts,
  because its clients end a round on their own), and removes `:next_pick`
  when the next field starts. Clients get it as `next_pick` in the public
  state (`public/1`).
  """
  import Ecto.Query

  require Logger

  alias Octomocto.{Repo, Stats}

  # The games that take fewer players than the other games (1 to 4)
  @max_players %{"whack" => 2}

  @doc """
  Adds the pick to the state of a game with a finished field, as
  `:next_pick`. The `kind` is the id of the game on the front page, for
  example `"memory"`. A game calls it one time for each field.

  The pick is only an invitation, so an error here must not stop the end
  of the game: then the state has no pick, and the clients show the game of
  the page (see `OctomoctoWeb.NextGame.pick/2`).
  """
  def put(state, kind) do
    players = Map.values(state.players)
    Map.put(state, :next_pick, choose(kind, state.id, histories(players)))
  rescue
    error ->
      Logger.error("No next game for #{kind} #{state.id}: " <> Exception.message(error))
      state
  end

  @doc "The pick in the state of a game for its clients, or nil."
  def public(state), do: Map.get(state, :next_pick)

  @doc """
  The pick for the players with the `histories` (see `histories/1`, one for
  each player) in a game of the `kind`: `%{game: id, new: boolean}`.
  """
  def choose(kind, seed, histories) do
    games =
      (Map.keys(Stats.result_schemas()) -- [kind])
      |> Enum.filter(&takes?(&1, length(histories)))
      |> Enum.sort()

    new_for = fn game -> Enum.count(histories, &(not is_map_key(&1, game))) end
    recent = fn game -> histories |> Enum.map(&Map.get(&1, game, 0)) |> Enum.sum() end

    case best(games, new_for) do
      {0, _games} ->
        {_count, most_played} = best(games, recent)
        %{game: one_of(most_played, seed), new: false}

      {_count, newest} ->
        %{game: one_of(newest, seed), new: length(histories) == 1}
    end
  end

  @doc "True when a game with the id of the front page takes this number of players."
  def takes?(game, players), do: players <= Map.get(@max_players, game, 4)

  # The largest value of the function, with the games that have it
  defp best(games, fun) do
    games |> Enum.group_by(fun) |> Enum.max_by(fn {value, _games} -> value end)
  end

  defp one_of(games, seed), do: Enum.at(games, :erlang.phash2(seed, length(games)))

  @doc """
  The history of each player (a map with `:user_id` and `:guest_id`), in
  the order of the players: a map with each game that the player played,
  and the number of results of the player in it in the last #{@days} days.
  A player with no user and no guest id has an empty history.
  """
  def histories(players) do
    user_ids = for %{user_id: id} <- players, id != nil, do: id
    guest_ids = for %{user_id: nil, guest_id: id} <- players, id != nil, do: id
    since = DateTime.add(DateTime.utc_now(), -@days, :day)

    rows =
      Stats.result_schemas()
      |> Enum.map(fn {game, schema} ->
        from r in schema,
          where: r.user_id in ^user_ids or r.guest_id in ^guest_ids,
          group_by: [r.user_id, r.guest_id],
          select: %{
            game: type(^game, :string),
            user_id: r.user_id,
            guest_id: r.guest_id,
            recent: count(r.id) |> filter(r.inserted_at >= ^since)
          }
      end)
      |> Enum.reduce(fn query, acc -> union_all(acc, ^query) end)
      |> Repo.all()

    for player <- players do
      rows
      |> Enum.filter(&of_player?(&1, player))
      |> Enum.group_by(& &1.game, & &1.recent)
      |> Map.new(fn {game, counts} -> {game, Enum.sum(counts)} end)
    end
  end

  # A result of a user is of the user, also when it has a guest id
  defp of_player?(row, %{user_id: user_id}) when user_id != nil, do: row.user_id == user_id
  defp of_player?(_row, %{guest_id: nil}), do: false
  defp of_player?(row, %{guest_id: guest_id}), do: row.guest_id == guest_id
end
