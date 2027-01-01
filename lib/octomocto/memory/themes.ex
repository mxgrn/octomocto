defmodule Octomocto.Memory.Themes do
  @moduledoc """
  The card themes of the Memory game. The images of a theme are in
  `priv/static/images/memory/<name>/`, with the names `1.svg` to `<cards>.svg`.
  The cover card shows the theme in the theme picker and the lobby. It is
  card 1, unless the theme sets a different `cover`. The theme picker
  marks a theme with `new: true` as new, and a theme with `hard: true` as
  hard: its cards are almost the same. A theme with `hidden: true` is
  not in the theme picker and no new game gets it. It stays here for the
  games and the results that have it.

  A theme with a `season` shows only in that season. The season is
  `{first, last}`, and the two days are in the season. The dates are in
  UTC. Out of its season, a theme is the same as a hidden theme.

  When each day is a `{month, day}`, the season is each year, and it can
  go into the next year. A day can also be a `{year, month, day}`. Then
  the season is only one time. A day without a year is then the nearest
  such day: after the first day, or before the last day. When the last
  day is `nil`, the season has no end: the theme shows from the first
  day, which must have a year.

  A `season` can also be a list of seasons. The theme shows in each of
  them. The themes of the four seasons of the year use this: when it is
  spring in one half of the world, it is autumn in the other half. Thus
  the two themes show together, two times each year.
  """

  @spring_and_autumn [{{3, 1}, {5, 31}}, {{9, 1}, {11, 30}}]
  @summer_and_winter [{{6, 1}, {8, 31}}, {{12, 1}, {2, 29}}]

  @themes [
    %{
      name: "christmas_26",
      title: "Christmas 26",
      cards: 100,
      cover: 76,
      new: true,
      season: {{12, 1}, {2027, 1, 14}}
    },
    %{
      name: "christmas_27",
      title: "Christmas 27",
      cards: 70,
      cover: 3,
      season: {{2027, 12, 1}, {1, 14}}
    },
    %{
      name: "childrens_day",
      title: "Children's Day",
      cards: 50,
      cover: 21,
      new: true,
      season: {{5, 25}, {6, 7}}
    },
    %{
      name: "valentines_day",
      title: "Valentine's Day",
      cards: 50,
      cover: 14,
      new: true,
      season: {{2, 1}, {2, 14}}
    },
    %{
      name: "winter",
      title: "Winter",
      cards: 50,
      cover: 31,
      new: true,
      season: @summer_and_winter
    },
    %{
      name: "summer",
      title: "Summer",
      cards: 50,
      cover: 6,
      new: true,
      season: @summer_and_winter
    },
    %{
      name: "autumn",
      title: "Autumn",
      cards: 50,
      cover: 45,
      new: true,
      season: @spring_and_autumn
    },
    %{name: "snowflakes", title: "Snowflakes", cards: 50, new: true, hard: true},
    %{
      name: "butterflies",
      title: "Butterflies",
      cards: 50,
      cover: 16,
      new: true,
      season: {{2027, 3, 1}, nil}
    },
    %{
      name: "japan",
      title: "Japan",
      cards: 168,
      cover: 76,
      new: true,
      hard: true,
      season: {{2027, 11, 3}, nil}
    },
    %{name: "sushi", title: "Sushi", cards: 50, cover: 2},
    %{name: "food", title: "Food", cards: 230, cover: 31},
    %{name: "desert", title: "Desert", cards: 50},
    %{name: "ocean", title: "Ocean", cards: 50, cover: 11},
    %{name: "monsters", title: "Monsters", cards: 100, cover: 4},
    %{name: "insects", title: "Insects", cards: 50},
    %{name: "eighties", title: "Eighties", cards: 40},
    %{
      name: "spring",
      title: "Spring",
      cards: 50,
      cover: 17,
      new: true,
      season: @spring_and_autumn
    },
    %{name: "flowers", title: "Flowers", cards: 50},
    %{name: "birds", title: "Birds", cards: 49},
    %{name: "pets", title: "Pets", cards: 50},
    %{name: "animals", title: "Animals", cards: 50},
    %{name: "fairy_tales", title: "Fairy Tales", cards: 50},
    %{name: "music", title: "Music", cards: 50},
    %{name: "halloween", title: "Halloween", cards: 48},
    %{name: "flags", title: "Flags", cards: 50, cover: 49},
    %{name: "cats", title: "Cats", cards: 50, hard: true}
  ]

  @doc """
  The themes that a new game can get on the `date`, in the order of the
  theme picker.
  """
  def list(date \\ Date.utc_today()), do: Enum.filter(@themes, &shown?(&1, date))

  defp shown?(theme, date), do: !theme[:hidden] and in_season?(theme[:season], date)

  @doc """
  True when the `date` is in the `season` of a theme (see the module
  documentation). A theme without a season is always in season.
  """
  def in_season?(nil, _date), do: true

  def in_season?(seasons, date) when is_list(seasons),
    do: Enum.any?(seasons, &in_season?(&1, date))

  def in_season?({{_, _} = first, {_, _} = last}, date) do
    day = {date.month, date.day}

    if first <= last,
      do: first <= day and day <= last,
      else: first <= day or day <= last
  end

  def in_season?({{year, month, day}, nil}, date),
    do: Date.compare(date, Date.new!(year, month, day)) != :lt

  def in_season?({first, last}, date) do
    {first, last} = dates(first, last)
    Date.compare(date, first) != :lt and Date.compare(date, last) != :gt
  end

  # The dates of a season that has a year in one or two of its days.
  defp dates({year, month, day}, {last_month, last_day}) do
    last_year = if {last_month, last_day} < {month, day}, do: year + 1, else: year
    {Date.new!(year, month, day), Date.new!(last_year, last_month, last_day)}
  end

  defp dates({month, day}, {last_year, last_month, last_day}) do
    year = if {month, day} > {last_month, last_day}, do: last_year - 1, else: last_year
    {Date.new!(year, month, day), Date.new!(last_year, last_month, last_day)}
  end

  defp dates({year, month, day}, {last_year, last_month, last_day}),
    do: {Date.new!(year, month, day), Date.new!(last_year, last_month, last_day)}

  @doc """
  True when the theme has a season that ends. A theme that shows from a
  day with no end is not seasonal.
  """
  def seasonal?(theme),
    do: theme[:season] |> List.wrap() |> Enum.any?(fn {_first, last} -> last != nil end)

  @doc """
  The themes of `list/1` in the order of the theme picker for a player
  with the `counts` of results for each theme name (see
  `Octomocto.Memory.theme_counts/2`). The new themes are first, so that
  the player sees them. Then the most used themes. The themes with the
  same count keep the order of `list/1`.
  """
  def by_use(counts, date \\ Date.utc_today()) do
    {new, others} = Enum.split_with(list(date), & &1[:new])
    new ++ Enum.sort_by(others, &(-Map.get(counts, &1.name, 0)))
  end

  @doc "Gives the theme with the name, also a theme that does not show, or nil."
  def get(name), do: Enum.find(@themes, &(&1.name == name))

  @doc "True when a new game can get the theme with the name on the `date`."
  def visible?(name, date \\ Date.utc_today()),
    do: Enum.any?(list(date), &(&1.name == name))

  @doc """
  The themes that have enough images for a field of `cards` cards in sets
  of `set` cards: each image can be in only one set of a field.
  """
  def for_field(set, cards), do: Enum.filter(list(), &(&1.cards * set >= cards))

  @doc """
  The theme for a new field: the `choice` when it has enough images, else
  a random theme with enough images. The choice "random" always gives a
  random theme.
  """
  def pick(choice, set, cards) do
    names = set |> for_field(cards) |> Enum.map(& &1.name)
    if choice in names, do: choice, else: Enum.random(names)
  end

  @doc "Gives the file name of the cover card of the theme with the name."
  def cover(name), do: "#{name |> get() |> Map.get(:cover, 1)}.svg"
end
