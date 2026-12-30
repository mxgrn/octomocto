defmodule Octomocto.DailyChallenge do
  @moduledoc """
  The daily challenge: one game with one configuration for all players,
  for one UTC day (see `Octomocto.DailyChallenge.Day`). The challenge
  changes at 00:00 UTC. A player can try as many times as the player
  wants, and the best run of each player, user or guest, is in the list of
  the day.

  For now, the game of each day is Memory (see `Octomocto.Memory.Daily`).
  Each game of the challenge has a module with:

    * `pick(date, previous)` - the configuration of the date; `previous`
      is the configuration of the day before when it had the same game,
      else nil
    * `start(day)` - starts a game of the day, gives its id
    * `best_results(day)` - the best run of each user and of each guest, the
      best first, each with its `:user` and `:guest`
    * `summaries(days, user_id, guest_id)` - for each of the days with
      results, by its date: the result of the `:winner`, `:mine`, the best
      result of the player with its position, or nil, and the `:total`
      number of the players
  """

  import Ecto.Query

  alias Octomocto.DailyChallenge.Day
  alias Octomocto.Repo

  @games %{"memory" => Octomocto.Memory.Daily}

  @topic "daily_challenge"
  @list_size 5
  @history_size 30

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

    * `:top` - the 5 best results, each with its `:position`, its
      `:result`, and `:mine?`, true for the result of the player
    * `:mine` - the best result of the player in the same form, when it is
      not in the top, else nil
    * `:total` - the number of the players with a result
  """
  def standings(%Day{} = day, scope, guest_id) do
    results = results(day, scope, guest_id)

    %{
      top: Enum.take(results, @list_size),
      mine: Enum.find(results, &(&1.position > @list_size and &1.mine?)),
      total: length(results)
    }
  end

  @doc """
  The best result of each player of the day, the best first, each in the
  form of `standings/3`.
  """
  def results(%Day{} = day, scope, guest_id) do
    day
    |> @games[day.game].best_results()
    |> Enum.with_index(1)
    |> Enum.map(fn {result, position} -> entry({position, result}, scope, guest_id) end)
  end

  defp entry(nil, _scope, _guest_id), do: nil

  defp entry({position, result}, scope, guest_id),
    do: %{position: position, result: result, mine?: mine?(result, scope, guest_id)}

  @doc "The number of the days that `history/3` gives at most."
  def history_size, do: @history_size

  @doc """
  The challenges of the past days, the newest first, at most
  `history_size/0`. Each has its `:day`, its `:winner`, and `:mine`, the
  best result of the player, both in the form of `standings/3` or nil, and
  the `:total` number of the players with a result.

  Options:

    * `:before` - only the days before this date, by default today
  """
  def history(scope, guest_id, opts \\ []) do
    before = Keyword.get_lazy(opts, :before, &Date.utc_today/0)

    days =
      Repo.all(
        from d in Day, where: d.date < ^before, order_by: [desc: d.date], limit: @history_size
      )

    summaries =
      for {game, days} <- Enum.group_by(days, & &1.game),
          summary <- @games[game].summaries(days, user_id(scope), guest_id),
          into: %{},
          do: summary

    for day <- days do
      summary = Map.get(summaries, day.date, %{winner: nil, mine: nil, total: 0})

      %{
        day: day,
        winner: entry(summary.winner, scope, guest_id),
        mine: entry(summary.mine, scope, guest_id),
        total: summary.total
      }
    end
  end

  @doc """
  The challenge of a day before today, or nil. It makes no challenge,
  not as `get/1`: the date can come from a URL.
  """
  def get_past(date) do
    if Date.before?(date, Date.utc_today()), do: Repo.get_by(Day, date: date)
  end

  @doc """
  The dates of the nearest past challenges as `{previous, next}`, each one
  nil when there is none.
  """
  def neighbors(%Day{date: date}) do
    Repo.one(
      from d in Day,
        where: d.date < ^Date.utc_today(),
        select: {filter(max(d.date), d.date < ^date), filter(min(d.date), d.date > ^date)}
    )
  end

  defp user_id(%{user: %{id: id}}), do: id
  defp user_id(_scope), do: nil

  # A signed-in user can also have a guest id, from before the sign-in
  defp mine?(result, %{user: %{id: user_id}}, _guest_id), do: result.user_id == user_id
  defp mine?(result, _scope, guest_id), do: guest_id != nil and result.guest_id == guest_id

  @doc "Subscribes the process to `{:daily_result, date}`: a new run of the day."
  def subscribe, do: Phoenix.PubSub.subscribe(Octomocto.PubSub, @topic)

  @doc "Tells the front pages that the list of the day changed."
  def broadcast_result(date),
    do: Phoenix.PubSub.broadcast(Octomocto.PubSub, @topic, {:daily_result, date})
end
