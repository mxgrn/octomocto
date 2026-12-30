defmodule Octomocto.Memory.Daily do
  @moduledoc """
  Memory as the game of the daily challenge (see
  `Octomocto.DailyChallenge`). The configuration of a day is a map with
  the `"theme"`, the `"set"` size, the number of `"cards"` and `"bombs"`,
  and the lock `"max_errors"`: the number of errors that the player can
  make (nil for no limit). The run stops at the next error (see
  `Octomocto.Memory.Game`). Only the errors that the game counts are
  errors here: the player saw the card before.

  All players get the same theme. The theme goes in turns through the
  themes that the players used most in the past 30 days, see
  `pick_theme/1`. The field and the lock are random, see `pick_board/2`.

  Each run has a new random field. A finished run is a result with the
  day in its settings (see `result_settings/4`). Thus it is not in the
  lists of the settings page: a field with a lock is not the same game.
  The best run of each user and of each guest is in the list of the day.
  """

  import Ecto.Query

  alias Octomocto.DailyChallenge.Day
  alias Octomocto.Memory
  alias Octomocto.Memory.{Result, Themes}
  alias Octomocto.Repo

  # {set, cards}. The fields are small, so that each day is easy enough for
  # most players, also with a lock or with bombs.
  @boards [{2, 16}, {2, 20}, {2, 24}, {3, 18}, {3, 24}]

  # The chance of each set size and of each lock, in percent
  @set_weights [{2, 70}, {3, 30}]
  @lock_weights [{nil, 40}, {2, 35}, {0, 25}]

  # One day in 4 has bombs, on a field with this number of cards or more,
  # and never with the lock with no errors
  @bomb_chance 0.25
  @bomb_min_cards 20

  @top_themes 10
  @top_days 30

  # The images that the field with the most sets needs
  @most_images @boards |> Enum.map(fn {set, cards} -> div(cards, set) end) |> Enum.max()

  @doc """
  The configuration of the `date`. The `previous` is the configuration of
  the day before, or nil.
  """
  def pick(date, previous) do
    theme = pick_theme(date)
    theme |> Themes.get() |> pick_board(previous) |> Map.put("theme", theme)
  end

  @doc """
  The name of the theme of the `date`. The theme comes from a pool: the 10
  themes with the most results in the 30 days before the date, when a new
  game can get them on the date, and each theme that is in its season.
  The runs of the daily challenge do not count, else the pool never
  changes. A theme in its season has no results at the start of the
  season, thus it needs no results. A season with no end is not a season
  here: such a theme enters the pool by its results.

  The theme of the pool that was the theme of the day longest ago is the
  theme, and before it, a theme that never was. With no results at all,
  each theme that a new game can get is in the pool.
  """
  def pick_theme(date) do
    shown = date |> Themes.list() |> Enum.filter(&(&1.cards >= @most_images))
    names = Enum.map(shown, & &1.name)

    seasonal = for %{season: {_first, last}} = theme <- shown, last != nil, do: theme.name
    top = Enum.filter(top_themes(date), &(&1 in names))

    pool =
      case Enum.uniq(seasonal ++ top) do
        [] -> Enum.shuffle(names)
        pool -> pool
      end

    last_days = last_days(date)

    # The sort is stable: of the themes that never were the theme of the
    # day, a theme in its season is first, because its time is short
    Enum.min_by(pool, &Map.get(last_days, &1, ~D[2000-01-01]), Date)
  end

  # The names of the themes with the most results before the date, the
  # most used first
  defp top_themes(date) do
    first = DateTime.new!(Date.add(date, -@top_days), ~T[00:00:00], "Etc/UTC")
    last = DateTime.new!(date, ~T[00:00:00], "Etc/UTC")

    from(r in Result,
      where: r.inserted_at >= ^first and r.inserted_at < ^last,
      where: not is_nil(r.theme) and is_nil(r.settings["daily"]),
      group_by: r.theme,
      order_by: [desc: count(), asc: r.theme],
      limit: @top_themes,
      select: r.theme
    )
    |> Repo.all()
  end

  # The last day before the date when each theme was the theme of the day
  defp last_days(date) do
    from(d in Day,
      where: d.game == "memory" and d.date < ^date,
      group_by: fragment("?->>'theme'", d.config),
      select: {fragment("?->>'theme'", d.config), max(d.date)}
    )
    |> Repo.all()
    |> Map.new()
  end

  @doc """
  A random field and lock for the `theme` (an item of `Themes`): the
  `"set"`, the `"cards"`, the `"bombs"` and the `"max_errors"`. A hard
  theme never has the lock with no errors: its cards are almost the same.
  A field with that lock never has bombs: each error stops the run, thus a
  bomb is almost no extra danger.
  The result is never the same as the `previous` one (the configuration of
  the day before, or nil).
  """
  def pick_board(theme, previous) do
    set = weighted(@set_weights)

    locks =
      if theme[:hard], do: Enum.reject(@lock_weights, &match?({0, _}, &1)), else: @lock_weights

    max_errors = weighted(locks)
    cards = Enum.random(for {^set, cards} <- @boards, do: cards)
    bombs? = max_errors != 0 and cards >= @bomb_min_cards and :rand.uniform() < @bomb_chance
    bombs = if bombs?, do: set, else: 0
    board = %{"set" => set, "cards" => cards, "bombs" => bombs, "max_errors" => max_errors}

    if previous && board == Map.take(previous, Map.keys(board)),
      do: pick_board(theme, previous),
      else: board
  end

  # One of the values of `[{value, weight}]`, by the weights
  defp weighted(weights) do
    total = weights |> Enum.map(&elem(&1, 1)) |> Enum.sum()
    roll = :rand.uniform(total)

    Enum.reduce_while(weights, roll, fn {value, weight}, roll ->
      if roll <= weight, do: {:halt, value}, else: {:cont, roll - weight}
    end)
  end

  @doc """
  The settings of a result of the daily challenge of the `date`, on a
  field of `cards` cards in sets of `set` cards with the `bombs`. They are
  the settings of a usual result for one player, with the day.
  """
  def result_settings(date, set, cards, bombs) do
    settings = %{"set" => set, "cards" => cards, "players" => 1, "daily" => Date.to_iso8601(date)}
    if bombs > 0, do: Map.put(settings, "bombs", bombs), else: settings
  end

  defp result_settings(%Day{date: date, config: config}),
    do: result_settings(date, config["set"], config["cards"], config["bombs"])

  @doc """
  Starts a game of the daily challenge of the `day`, and gives its id. The
  game is for one player, and others can watch it in the ongoing games
  (see `Octomocto.Lobby`).
  """
  def start(%Day{date: date, config: config}) do
    Memory.create_game(%{
      theme: config["theme"],
      set: config["set"],
      cards: config["cards"],
      bombs: config["bombs"],
      players: 1,
      public: true,
      daily: %{date: date, max_errors: config["max_errors"]}
    })
  end

  @doc """
  The best run of each user and of each guest in the daily challenge of
  the `day`, the fastest first, each with its user and its guest. A run of
  a guest without an id is not in the list.
  """
  def best_results(%Day{} = day) do
    best_of_each_player =
      from(r in Result,
        where: r.settings == type(^result_settings(day), :map),
        where: not is_nil(r.user_id) or not is_nil(r.guest_id),
        distinct: [r.user_id, r.guest_id],
        order_by: [asc: r.user_id, asc: r.guest_id, asc: r.elapsed_ms, asc: r.inserted_at]
      )

    from(r in subquery(best_of_each_player),
      order_by: [asc: r.elapsed_ms, asc: r.inserted_at],
      preload: [:user, :guest]
    )
    |> Repo.all()
  end

  @doc """
  The winner of each of the `days`, the best run of the user, else of the
  guest, and the number of the players, as a map from the date to
  `%{winner: run, mine: run, total: total}`. A run is
  `{position, result}`, or nil. The positions are the same as the order of
  `best_results/1`. A day with no runs is not in the map.
  """
  def summaries(days, user_id, guest_id) do
    settings = Enum.map(days, &result_settings/1)

    best_of_each_player =
      from(r in Result,
        where: r.settings in type(^settings, {:array, :map}),
        where: not is_nil(r.user_id) or not is_nil(r.guest_id),
        distinct: [r.settings, r.user_id, r.guest_id],
        order_by: [
          asc: r.settings,
          asc: r.user_id,
          asc: r.guest_id,
          asc: r.elapsed_ms,
          asc: r.inserted_at
        ]
      )

    positions =
      from(r in subquery(best_of_each_player),
        windows: [
          day: [partition_by: r.settings],
          ranking: [partition_by: r.settings, order_by: [r.elapsed_ms, r.inserted_at]]
        ],
        select: %{
          id: r.id,
          position: over(row_number(), :ranking),
          total: over(count(), :day)
        }
      )

    from(r in Result,
      join: p in subquery(positions),
      on: p.id == r.id,
      where: ^mine(user_id, guest_id),
      or_where: p.position == 1,
      select: {p.position, r, p.total},
      preload: [:user, :guest]
    )
    |> Repo.all()
    |> Enum.group_by(fn {_position, result, _total} ->
      Date.from_iso8601!(result.settings["daily"])
    end)
    |> Map.new(fn {date, [{_position, _result, total} | _] = rows} ->
      runs = for {position, result, _total} <- rows, do: {position, result}

      {date,
       %{
         winner: Enum.find(runs, &match?({1, _result}, &1)),
         mine: Enum.find(runs, fn {_position, result} -> mine?(result, user_id, guest_id) end),
         total: total
       }}
    end)
  end

  # A signed-in user can also have a guest id, from before the sign-in
  defp mine(nil, nil), do: dynamic(false)
  defp mine(nil, guest_id), do: dynamic([r], r.guest_id == ^guest_id)
  defp mine(user_id, _guest_id), do: dynamic([r], r.user_id == ^user_id)

  defp mine?(_result, nil, nil), do: false
  defp mine?(result, nil, guest_id), do: result.guest_id == guest_id
  defp mine?(result, user_id, _guest_id), do: result.user_id == user_id
end
