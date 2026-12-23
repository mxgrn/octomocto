defmodule OctomoctoWeb.StatsLive do
  @moduledoc """
  The page with the number of games played in each of the last days. A
  LiveView, so that a click on a game in the selector at the top
  (`games_selector/1`) adds the game to all stats of the page or removes it.
  The selector is also the legend of the chart.

  All stats pages show the 30 days before today, because the counts of today
  are not complete. The day tabs (`days_tabs/1`) add `?days=7`, and then the
  pages show 7 days. The "Include today" toggle (`today_toggle/1`) adds
  `?today=1`, and then the pages show the last days with today. The links
  between the stats pages keep the tab and the toggle.
  """
  use OctomoctoWeb, :live_view

  on_mount {OctomoctoWeb.SiteBanners, nil}

  alias Octomocto.Stats
  alias OctomoctoWeb.{GameIcons, HomeLive, PlayerLive}

  # The numbers of days of the tabs of the stats pages. The first is the default.
  @days [30, 7]

  # The size of the SVG coordinates of the chart. The SVG stretches to the
  # size of the plot, so only the proportions of the values are important.
  @width 1000
  @height 200

  # The number of horizontal lines above the zero line
  @ticks 4

  # The number of line colors, `--series-1` to `--series-10` in `app.css`
  @colors 10

  def mount(_params, _session, socket) do
    {:ok, assign(socket, noindex: true, hidden: MapSet.new(), total_line?: true)}
  end

  def handle_params(params, _uri, socket) do
    today? = today?(params)
    days_count = days(params)
    {count, last} = period(today?, days_count)
    days = Stats.games_per_day(count, last)

    {:noreply,
     socket
     |> assign(
       page_title: "#{days_count}-day stats",
       today?: today?,
       days_count: days_count,
       last_day: last,
       all_days: days,
       today: if(today?, do: List.last(days), else: hd(Stats.games_per_day(1))),
       all_games: games_by_count(days)
     )
     |> assign_selected()}
  end

  def handle_event("toggle_game", %{"id" => id}, socket) do
    hidden = socket.assigns.hidden

    hidden =
      if MapSet.member?(hidden, id), do: MapSet.delete(hidden, id), else: MapSet.put(hidden, id)

    {:noreply, socket |> assign(hidden: hidden) |> assign_selected()}
  end

  def handle_event("toggle_total_line", _params, socket) do
    {:noreply, update(socket, :total_line?, &not/1)}
  end

  # The stats of the games that are selected at the top of the page
  defp assign_selected(socket) do
    %{all_days: all_days, all_games: all_games, today: today, hidden: hidden} = socket.assigns
    %{days_count: count, last_day: last} = socket.assigns
    games = Enum.reject(all_games, &MapSet.member?(hidden, &1.id))
    days = Enum.map(all_days, &Map.put(&1, :total, games_total(&1, games)))

    assign(socket,
      games: games,
      days: days,
      total: Enum.sum_by(days, & &1.total),
      today_total: games_total(today, games),
      by_language: Stats.games_by_language(count, last, Enum.map(games, & &1.id))
    )
  end

  @doc "True when the URL `params` of a stats page include today."
  def today?(params), do: params["today"] == "1"

  @doc """
  The number of days in the URL `params` of a stats page: one of #{inspect(@days)}.
  A different value or no value gives #{hd(@days)}.
  """
  def days(params) do
    Enum.find(@days, hd(@days), &(Integer.to_string(&1) == params["days"]))
  end

  @doc """
  The days of the stats pages as `{count, last day}`: the last `days` days
  with today, or the `days` days before today without it.
  """
  def period(true = _today?, days), do: {days, Date.utc_today()}
  def period(false, days), do: {days, Date.add(Date.utc_today(), -1)}

  @doc """
  The `path` of a stats page, with `?days=` when the number of days is not
  the default, and with `today=1` when the page includes today.
  """
  def stats_path(path, today?, days) do
    query =
      [{"days", days != hd(@days) && days}, {"today", today? && 1}]
      |> Enum.filter(fn {_key, value} -> value end)

    if query == [], do: path, else: path <> "?" <> URI.encode_query(query)
  end

  @doc "The days of the stats pages in a sentence, for example \"the last 30 days\"."
  def period_text(true = _today?, days), do: "the last #{days} days"
  def period_text(false, days), do: "the #{days} days before today"

  @doc "The days of the stats pages as a short label, for example \"Last 30 days\"."
  def period_label(true = _today?, days), do: "Last #{days} days"
  def period_label(false, days), do: "#{days} days before today"

  @doc """
  Renders the tabs of the stats pages, one for each number of days. A click
  patches the page to the URL with the number of days of the tab.
  """
  attr :days, :integer, required: true, doc: "the number of days of the page"
  attr :today?, :boolean, required: true, doc: "true when the page includes today"
  attr :path, :string, required: true, doc: "the path of the page, without the query"

  def days_tabs(assigns) do
    assigns = assign(assigns, :tabs, @days)

    ~H"""
    <nav
      id="days-tabs"
      class="inline-flex w-fit shrink-0 gap-1 rounded-full bg-base-content/5 p-1 text-sm font-semibold"
    >
      <.link
        :for={days <- @tabs}
        id={"days-#{days}"}
        patch={stats_path(@path, @today?, days)}
        replace
        aria-current={days == @days && "page"}
        class={[
          "rounded-full px-4 py-1.5 transition",
          if(days == @days,
            do: "bg-white text-octo-indigo shadow-sm dark:bg-base-100 dark:text-octo-indigo-light",
            else: "text-base-content/60 hover:text-base-content"
          )
        ]}
      >
        {days} days
      </.link>
    </nav>
    """
  end

  @doc """
  Renders the "Include today" switch of the stats pages. A click patches
  the page to the URL with the other state of the switch.
  """
  attr :on, :boolean, required: true, doc: "true when the page includes today"
  attr :days, :integer, required: true, doc: "the number of days of the page"
  attr :path, :string, required: true, doc: "the path of the page, without the query"

  def today_toggle(assigns) do
    ~H"""
    <.link
      id="include-today"
      patch={stats_path(@path, not @on, @days)}
      replace
      role="switch"
      aria-checked={to_string(@on)}
      class="group inline-flex shrink-0 items-center gap-2 rounded-full py-1 text-sm text-base-content/70 transition hover:text-base-content"
    >
      <span class={[
        "relative h-5 w-9 rounded-full transition-colors duration-200",
        if(@on,
          do: "bg-octo-indigo dark:bg-octo-indigo-light",
          else: "bg-base-content/20 group-hover:bg-base-content/30"
        )
      ]}>
        <span class={[
          "absolute top-0.5 left-0.5 size-4 rounded-full bg-white shadow-sm transition-transform duration-200",
          @on && "translate-x-4"
        ]}></span>
      </span>
      Include today
    </.link>
    """
  end

  @doc """
  Renders the "By language" section of the stats pages: the languages of
  `Octomocto.Stats.games_by_language/3`, each with a graph of its games per
  day. The languages link to their stats pages.
  """
  attr :languages, :list, required: true, doc: "the languages, the most played first"
  attr :today?, :boolean, required: true, doc: "true when the page includes today"
  attr :days, :integer, required: true, doc: "the number of days of the page"
  attr :last_day, Date, required: true, doc: "the date of the last day of the page"

  def languages_section(assigns) do
    most = assigns.languages |> Enum.map(& &1.count) |> Enum.max(fn -> 0 end)
    assigns = assign(assigns, :most, most)

    ~H"""
    <section
      id="games-by-language"
      class="rounded-2xl bg-white p-5 shadow-sm ring-1 ring-base-content/10 dark:bg-base-100 sm:p-6"
    >
      <div class="flex items-baseline justify-between gap-4">
        <h2 class="font-semibold text-octo-navy dark:text-base-content">By language</h2>
        <span class="text-xs text-base-content/50">{period_label(@today?, @days)}</span>
      </div>
      <p class="mt-1 mb-4 text-sm text-base-content/60">
        The browser language of the players. A game with players of two languages counts for each.
      </p>
      <p :if={@languages == []} class="text-sm text-base-content/60">No games yet.</p>
      <ul :if={@languages != []} class="flex flex-col gap-3">
        <li :for={item <- @languages} id={"stats-language-#{item.language}"} class="text-sm">
          <div class="flex items-center justify-between gap-4">
            <.link
              navigate={stats_path(~p"/stats/languages/#{item.language}", @today?, @days)}
              class="font-medium text-octo-navy transition hover:text-octo-indigo dark:text-base-content dark:hover:text-octo-indigo-light"
            >
              {item.language}
            </.link>
            <span class="flex items-center gap-3">
              <PlayerLive.sparkline
                id={"stats-language-activity-#{item.language}"}
                days={item.days}
                last_day={@last_day}
              />
              <%!-- 5ch: the counts of the languages have up to five digits --%>
              <span class="min-w-[5ch] text-right font-semibold text-octo-navy tabular-nums dark:text-base-content">
                {item.count}
              </span>
            </span>
          </div>
          <div class="mt-1.5 h-1.5 overflow-hidden rounded-full bg-base-content/5">
            <div
              class="h-full rounded-full bg-octo-indigo dark:bg-octo-indigo-light"
              style={"width: #{if @most > 0, do: item.count / @most * 100, else: 0}%"}
            >
            </div>
          </div>
        </li>
      </ul>
    </section>
    """
  end

  # The games of the front page with their counts in each day, their totals
  # for all days, the part of the total with more than one player, and their
  # places `n` in the list (from 1), the most played first. The place gives
  # the color of the game, so it does not change with the selected games.
  defp games_by_count(days) do
    HomeLive.games()
    |> Enum.map(fn game ->
      counts = Enum.map(days, &games_in(&1, game))

      Map.merge(game, %{
        days: counts,
        count: Enum.sum(counts),
        multiplayer: Enum.sum_by(days, &Map.get(&1.multiplayer, game.id, 0))
      })
    end)
    |> Enum.sort_by(& &1.count, :desc)
    |> Enum.with_index(1)
    |> Enum.map(fn {game, n} -> Map.put(game, :n, n) end)
  end

  @doc """
  Renders the selector of the games of the page, which is also the legend of
  the chart (`games_chart/1`). A click on a game sends `toggle_game` with the
  id of the game. A pointer on a selected game (or the keyboard focus) makes
  the lines of the other games in the chart pale (see `[data-legend]` in
  `app.css`).
  """
  attr :games, :list, required: true, doc: "all games of the front page, the most played first"
  attr :hidden, :any, required: true, doc: "the ids of the games that are not selected, a MapSet"

  def games_selector(assigns) do
    ~H"""
    <ul id="games-selector" aria-label="Games" class="-ml-2 flex flex-wrap gap-1 text-xs">
      <li :for={game <- @games}>
        <button
          id={"legend-#{game.id}"}
          type="button"
          phx-click="toggle_game"
          phx-value-id={game.id}
          data-legend={game.n}
          aria-pressed={to_string(not MapSet.member?(@hidden, game.id))}
          class={legend_class()}
        >
          <span
            class="h-0.5 w-3 rounded-full transition"
            style={
              if MapSet.member?(@hidden, game.id),
                do: "background-color: currentColor",
                else: "background-color: #{series_color(game.n)}"
            }
          ></span>
          {game.name}
        </button>
      </li>
    </ul>
    """
  end

  # The classes of a button that shows or hides a line of the chart
  defp legend_class do
    [
      "flex items-center gap-1.5 rounded-full px-2 py-1 transition",
      "text-base-content/70 hover:bg-base-content/5 hover:text-base-content active:scale-95",
      "aria-[pressed=false]:text-base-content/35 aria-[pressed=false]:line-through"
    ]
  end

  @doc """
  Renders a line chart with one line for each game, as in Google Analytics.
  A pointer on a day (or the keyboard focus) shows a vertical line, a dot on
  each game with games in the day, and the counts of all games in the day.
  Each game has a fixed color (see `--series-1` to `--series-10` in
  `app.css`), in the order of the games, the most played first. After the
  tenth game the colors start again, so the games with the same color are
  far apart in the number of games. The legend is `games_selector/1`. The
  total is a line with the sum of the games in each day. A click on the
  "Total" button sends `toggle_total_line`. When the total line is shown,
  the y-axis fits it.
  """
  attr :days, :list,
    required: true,
    doc: "the days of `Octomocto.Stats.games_per_day/2`, with the totals of the `games`"

  attr :games, :list, required: true, doc: "the selected games, the most played first"
  attr :total?, :boolean, required: true, doc: "true to show the total line"

  def games_chart(assigns) do
    totals = Enum.map(assigns.days, & &1.total)

    counts =
      for(day <- assigns.days, game <- assigns.games, do: games_in(day, game)) ++
        if assigns.total?, do: totals, else: []

    step = days_step(counts)
    max = step * @ticks
    count = length(assigns.days)

    series =
      Enum.map(assigns.games, fn game ->
        points =
          assigns.days
          |> Enum.with_index()
          |> Enum.map(fn {day, i} ->
            {(i + 0.5) * @width / count, @height - games_in(day, game) / max * @height}
          end)

        %{game: game, color: series_color(game.n), line: line_path(points)}
      end)

    total_line =
      if assigns.total? do
        totals
        |> Enum.with_index()
        |> Enum.map(fn {total, i} ->
          {(i + 0.5) * @width / count, @height - total / max * @height}
        end)
        |> line_path()
      end

    assigns =
      assign(assigns,
        max: max,
        ticks: Enum.map(0..@ticks, &(&1 * step)),
        count: count,
        series: series,
        total_line: total_line,
        view_box: "0 0 #{@width} #{@height}"
      )

    ~H"""
    <div id="games-chart" class="select-none">
      <button
        id="legend-total"
        type="button"
        phx-click="toggle_total_line"
        data-legend="total"
        aria-pressed={to_string(@total?)}
        class={["mt-6 -ml-2 text-xs font-medium", legend_class()]}
      >
        <span class="h-0.5 w-3 rounded-full bg-current transition"></span> Total
      </button>

      <div class="relative mt-6 ml-10 h-56 sm:h-64">
        <div
          :for={tick <- @ticks}
          class="absolute inset-x-0 border-t border-base-content/10"
          style={"bottom: #{percent(tick, @max)}%"}
        >
          <span class="absolute -left-10 w-8 -translate-y-1/2 text-right text-xs text-base-content/50 tabular-nums">
            {compact(tick)}
          </span>
        </div>

        <svg
          viewBox={@view_box}
          preserveAspectRatio="none"
          aria-hidden="true"
          class="absolute inset-0 size-full overflow-visible"
        >
          <path
            :for={s <- @series}
            d={s.line}
            data-series={s.game.n}
            fill="none"
            stroke={s.color}
            stroke-width="2"
            stroke-linejoin="round"
            stroke-linecap="round"
            vector-effect="non-scaling-stroke"
          />
          <path
            :if={@total?}
            d={@total_line}
            data-series="total"
            fill="none"
            stroke="currentColor"
            stroke-width="2"
            stroke-dasharray="4 4"
            stroke-opacity="0.6"
            stroke-linejoin="round"
            stroke-linecap="round"
            vector-effect="non-scaling-stroke"
            class="text-octo-navy dark:text-base-content"
          />
        </svg>

        <div class="absolute inset-0 flex" role="group" aria-label="Games played per day">
          <div
            :for={{day, i} <- Enum.with_index(@days)}
            id={"day-#{day.date}"}
            tabindex="0"
            role="img"
            aria-label={"#{long_date(day.date)}: #{games_label(day.total)}"}
            class="group relative h-full flex-1 outline-none"
          >
            <div class="absolute inset-y-0 left-1/2 w-px bg-base-content/25 opacity-0 transition group-hover:opacity-100 group-focus-visible:opacity-100">
            </div>
            <div
              :if={@total? and day.total > 0}
              class="absolute left-1/2 size-2.5 -translate-x-1/2 translate-y-1/2 rounded-full bg-octo-navy opacity-0 ring-2 ring-base-100 transition group-hover:opacity-100 group-focus-visible:opacity-100 dark:bg-base-content"
              style={"bottom: #{percent(day.total, @max)}%"}
            >
            </div>
            <div
              :for={s <- @series}
              :if={games_in(day, s.game) > 0}
              class="absolute left-1/2 size-2.5 -translate-x-1/2 translate-y-1/2 rounded-full opacity-0 ring-2 ring-base-100 transition group-hover:opacity-100 group-focus-visible:opacity-100"
              style={"bottom: #{percent(games_in(day, s.game), @max)}%; background-color: #{s.color}"}
            >
            </div>
            <div class={[
              "pointer-events-none absolute top-0 z-10 w-max min-w-40 rounded-xl bg-base-100 px-3 py-2 shadow-lg ring-1 ring-base-content/10",
              "translate-y-1 opacity-0 transition group-hover:translate-y-0 group-hover:opacity-100 group-focus-visible:translate-y-0 group-focus-visible:opacity-100",
              if(i < @count * 0.6, do: "left-1/2 ml-3", else: "right-1/2 mr-3")
            ]}>
              <p class="text-xs text-base-content/60">{long_date(day.date)}</p>
              <p class="text-lg font-semibold text-octo-navy dark:text-base-content">
                {games_label(day.total)}
              </p>
              <ul :if={@series != []} class="mt-1 space-y-0.5 text-xs">
                <li
                  :for={s <- Enum.sort_by(@series, &games_in(day, &1.game), :desc)}
                  class={[
                    "flex items-center gap-1.5",
                    games_in(day, s.game) == 0 && "opacity-50"
                  ]}
                >
                  <span class="h-0.5 w-3 shrink-0 rounded-full" style={"background-color: #{s.color}"}></span>
                  <span class="flex-1 text-base-content/70">{s.game.name}</span>
                  <span class="pl-3 font-semibold text-octo-navy tabular-nums dark:text-base-content">
                    {games_in(day, s.game)}
                  </span>
                </li>
              </ul>
            </div>
          </div>
        </div>
      </div>

      <div class="mt-2 ml-10 flex text-xs text-base-content/50" aria-hidden="true">
        <div :for={{day, i} <- Enum.with_index(@days)} class="relative h-4 flex-1">
          <span
            :if={rem(@count - 1 - i, if(@count > 7, do: 7, else: 1)) == 0}
            class="absolute left-1/2 -translate-x-1/2 whitespace-nowrap"
          >
            {short_date(day.date)}
          </span>
        </div>
      </div>
    </div>
    """
  end

  # The color of the line of the game `n` of the legend
  defp series_color(n), do: "var(--series-#{rem(n - 1, @colors) + 1})"

  # The number of the games in a day of all `games`
  defp games_total(day, games), do: Enum.sum_by(games, &games_in(day, &1))

  # The number of the games of one kind in a day
  defp games_in(day, game), do: Map.get(day.by_game, game.id, 0)

  # The distance between two horizontal lines: a round number, so that the
  # top line is at the largest of the counts or above it
  defp days_step(counts) do
    most = Enum.max(counts, fn -> 0 end)
    raw = max(most / @ticks, 1)
    magnitude = 10 ** floor(:math.log10(raw))

    nice = Enum.find([1, 2, 3, 4, 5, 10], &(raw <= &1 * magnitude))

    nice * magnitude
  end

  defp line_path([{x, y} | rest]),
    do: Enum.reduce(rest, "M#{x},#{y}", fn {x, y}, path -> path <> " L#{x},#{y}" end)

  defp percent(value, max), do: value / max * 100

  # A count in a short form, for example 1.2K for 1200
  defp compact(n) when n >= 1000 do
    value = Float.round(n / 1000, 1)
    if value == trunc(value), do: "#{trunc(value)}K", else: "#{value}K"
  end

  defp compact(n), do: Integer.to_string(n)

  defp games_label(1), do: "1 game"
  defp games_label(n), do: "#{n} games"

  defp short_date(date), do: Calendar.strftime(date, "%b %-d")
  defp long_date(date), do: Calendar.strftime(date, "%a, %b %-d")
end
