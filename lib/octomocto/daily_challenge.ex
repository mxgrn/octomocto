defmodule Octomocto.DailyChallenge do
  @moduledoc """
  The daily challenge: one game with one configuration for all players,
  for one UTC day (see `Octomocto.DailyChallenge.Day`). The challenge
  changes at 00:00 UTC. A player can try as many times as the player
  wants, and the best run of each signed-in user is in the list of the
  day.

  For now, the game of each day is Memory (see `Octomocto.Memory.Daily`).
  Each game of the challenge has a module with:

    * `pick(date, previous)` - the configuration of the date; `previous`
      is the configuration of the day before when it had the same game,
      else nil
    * `start(day)` - starts a game of the day, gives its id
    * `best_results(day)` - the best run of each signed-in user, the
      best first, each with its `:user`
    * `guest_position(day, guest_id, results)` - the position that the
      best run of the guest would have in the `results`, or nil
  """

  import Ecto.Query

  alias Octomocto.DailyChallenge.Day
  alias Octomocto.Repo

  @games %{"memory" => Octomocto.Memory.Daily}

  @topic "daily_challenge"
  @list_size 5

  @doc """
  The challenge of the `date`. The first call of a day makes it and
  stores it. Two nodes can make it at the same time: the first row stays.
  """
  def get(date \\ Date.utc_today()) do
    Repo.get_by(Day, date: date) || create(date)
  end

  defp create(date) do
    game = "memory"

    previous =
      Repo.one(
        from d in Day, where: d.date == ^Date.add(date, -1) and d.game == ^game, select: d.config
      )

    Repo.insert!(
      %Day{date: date, game: game, config: @games[game].pick(date, previous)},
      on_conflict: :nothing,
      conflict_target: :date
    )

    Repo.get_by!(Day, date: date)
  end

  @doc "The time when the challenge ends: the start of the next day in UTC."
  def ends_at(%Day{date: date}), do: DateTime.new!(Date.add(date, 1), ~T[00:00:00], "Etc/UTC")

  @doc "Starts a game of the challenge, and gives its id."
  def start_game(%Day{} = day), do: @games[day.game].start(day)

  @doc """
  The list of the challenge for the scope's user, else for the guest with
  the `guest_id` (nil for a guest with no id):

    * `:top` - the 5 best results, each with its `:position` and
      `:result`
    * `:mine` - the best result of the user in the same form, when it is
      not in the top, else nil
    * `:guest_position` - the position that the best run of the guest
      would have, or nil. Guests are not in the list.
  """
  def standings(%Day{} = day, scope, guest_id) do
    module = @games[day.game]

    results =
      day
      |> module.best_results()
      |> Enum.with_index(1)
      |> Enum.map(fn {result, position} -> %{position: position, result: result} end)

    user_id = with %{user: %{id: id}} <- scope, do: id

    %{
      top: Enum.take(results, @list_size),
      mine: Enum.find(results, &(&1.position > @list_size and &1.result.user_id == user_id)),
      guest_position:
        if(user_id == nil and guest_id != nil,
          do: module.guest_position(day, guest_id, Enum.map(results, & &1.result))
        )
    }
  end

  @doc "Subscribes the process to `{:daily_result, date}`: a new run of the day."
  def subscribe, do: Phoenix.PubSub.subscribe(Octomocto.PubSub, @topic)

  @doc "Tells the front pages that the list of the day changed."
  def broadcast_result(date),
    do: Phoenix.PubSub.broadcast(Octomocto.PubSub, @topic, {:daily_result, date})
end
