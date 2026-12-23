defmodule OctomoctoWeb.SudokuLive do
  use OctomoctoWeb, :live_view

  on_mount {OctomoctoWeb.SiteBanners, "sudoku"}
  on_mount OctomoctoWeb.BestResults

  # The same settings and result lists as on the Nimble Mosaic page
  import OctomoctoWeb.SettingsComponents,
    only: [
      preview_rows: 1,
      sparkline: 1,
      setting: 1,
      option: 1,
      score_list: 1,
      player_list: 1,
      result_row: 1,
      result_pill: 1,
      format_time: 1,
      player_name: 1
    ]

  import OctomoctoWeb.GamePageComponents

  alias Octomocto.{Lobby, Sudoku}
  alias OctomoctoWeb.{Locale, MatchPage, SavedSettings, SudokuChannel}
  alias Octomocto.Sudoku.{Game, Puzzle, Store}

  def mount(params, _session, socket) do
    # The settings of the next puzzle of a match, see `OctomoctoWeb.MatchPage`
    match = MatchPage.load(params["match"], socket, Game, SudokuChannel)
    MatchPage.subscribe(socket, match, Game)

    {:ok,
     socket
     |> assign([rules: rules(), match: match] ++ seo())
     |> assign_lobby(Lobby.entries(Game, Store))
     |> assign(watchers: Lobby.watchers(Game))
     |> assign_lobby_title(dgettext("sudoku", "Sudoku Race"))}
  end

  @doc "The title and the description of the sudoku pages, for search engines."
  def seo do
    [
      page_title: dgettext("sudoku", "Multiplayer Sudoku Online: Race Your Friends"),
      page_description:
        dgettext(
          "sudoku",
          "Play sudoku online alone or with up to 3 friends on the same grid. The first to put the correct digit in a cell gets the point. Free, no sign-up."
        )
    ]
  end

  # The params of the settings. Without them, the page shows the settings
  # that the user chose last.
  @settings_params ["players", "difficulty", "visibility"]

  def handle_params(params, uri, socket) do
    %{match: match, locale: locale} = socket.assigns

    settings =
      socket |> settings_params(params, match) |> settings() |> Map.put(:match, match && match.id)

    SavedSettings.save_change(socket, "sudoku", settings, query(%{settings | match: nil}, []))

    filter = %{"difficulty" => settings.difficulty, "players" => settings.players}

    lobby? = socket.assigns.live_action == :lobby
    canonical_url = OctomoctoWeb.Endpoint.url() <> Locale.path(locale, ~p"/sudoku")

    {:noreply,
     assign(socket,
       settings: settings,
       # The lobby is a tab of the game page, so search engines get the game page
       canonical_url: canonical_url,
       alternate_urls: Locale.alternate_urls(uri, canonical_url, "sudoku", ~p"/sudoku"),
       # The other language keeps the settings of the New game tab
       languages:
         Locale.languages(
           "sudoku",
           locale,
           if(lobby?, do: ~p"/sudoku/lobby", else: ~p"/sudoku?#{query(settings, [])}")
         ),
       user_results: user_results(socket.assigns.current_scope, filter)
     )
     |> OctomoctoWeb.BestResults.assign_best(Sudoku, filter)
     |> OctomoctoWeb.ResultsPreview.assign_preview(:elapsed_ms, lower_better: true)}
  end

  # A match has its own settings
  defp settings_params(socket, params, nil),
    do: SavedSettings.params(socket, "sudoku", params, @settings_params)

  defp settings_params(_socket, params, %{settings: state} = match),
    do: MatchPage.params(params, match, %{"difficulty" => state.difficulty})

  # The score of the match shows the changes of the players
  def handle_info({:sudoku_state, state}, socket) do
    {:noreply, update(socket, :match, &%{&1 | state: state})}
  end

  # The players of the match go to the next game (see `OctomoctoWeb.NextGame`).
  # The settings page stays.
  def handle_info({:next_game, _id}, socket), do: {:noreply, socket}

  def handle_info({:lobby_changed, _game, id, entry}, socket) do
    {:noreply, assign_lobby(socket, Lobby.put_entry(socket.assigns.lobby, id, entry))}
  end

  # A watcher came or left, see `Octomocto.Lobby.watch/3`
  def handle_info(%Phoenix.Socket.Broadcast{event: "presence_diff"}, socket) do
    {:noreply, assign(socket, watchers: Lobby.watchers(Game))}
  end

  @doc """
  Starts a game in the default settings for the number of players, and
  gives its id. See `OctomoctoWeb.NextGame`.
  """
  def create_default_game(players, public) do
    # Any player can start the next game, thus it has no creator (see
    # `Octomocto.Seats`)
    %{settings(%{"players" => Integer.to_string(players)}) | public: public}
    |> Map.put(:creator, false)
    |> Sudoku.create_game()
  end

  # The next puzzle of the match, in the same game
  def handle_event("new_game", _params, %{assigns: %{match: %{player_id: id} = match}} = socket)
      when is_binary(id) do
    %{settings: settings, locale: locale} = socket.assigns

    MatchPage.start(Game, match, Map.take(settings, [:difficulty]))

    {:noreply, redirect(socket, to: Locale.path(locale, ~p"/sudoku/#{match.id}"))}
  end

  def handle_event("new_game", _params, socket) do
    id = Sudoku.create_game(socket.assigns.settings)
    {:noreply, redirect(socket, to: Locale.path(socket.assigns.locale, ~p"/sudoku/#{id}"))}
  end

  # One player, an easy puzzle and a public game, when the params do not
  # say otherwise
  defp settings(params) do
    players =
      case Integer.parse(params["players"] || "") do
        {n, ""} when n in 1..4 -> n
        _ -> 1
      end

    difficulty =
      if params["difficulty"] in Puzzle.difficulties(), do: params["difficulty"], else: "easy"

    %{
      players: players,
      difficulty: difficulty,
      public: params["visibility"] != "private",
      match: nil
    }
  end

  defp assign_lobby(socket, entries) do
    assign(socket, lobby: entries, lobby_games: Lobby.games(entries))
  end

  # Nil for a guest
  defp user_results(%{user: _} = scope, filter), do: Sudoku.user_results(scope, filter)
  defp user_results(nil, _filter), do: nil

  defp rules do
    [
      dgettext(
        "sudoku",
        "The grid has 9 rows, 9 columns and 9 boxes of 3 by 3 cells. Put a digit from 1 to 9 in each empty cell."
      ),
      dgettext("sudoku", "Each row, each column and each box must have each digit one time."),
      dgettext(
        "sudoku",
        "Click a cell, then click a digit below the grid. You can also type the digit, and move with the arrow keys."
      ),
      dgettext(
        "sudoku",
        "A correct digit stays and gets your color. A wrong digit shakes and changes nothing."
      ),
      dgettext(
        "sudoku",
        "All players fill the same grid. The first player who puts the correct digit in a cell gets the point."
      ),
      dgettext(
        "sudoku",
        "The game ends when all cells are full. Alone, solve the puzzle as fast as you can. With other players, fill the most cells."
      )
    ]
  end

  attr :class, :string, default: nil

  # A small sudoku grid with some digits, the icon of the game
  defp grid_icon(assigns) do
    ~H"""
    <svg viewBox="0 0 36 36" class={@class} aria-hidden="true">
      <rect
        x="1"
        y="1"
        width="34"
        height="34"
        rx="5"
        class="fill-white stroke-base-content/15"
        stroke-width="1.5"
      />
      <path d="M12.33 3v30M23.67 3v30M3 12.33h30M3 23.67h30" class="stroke-base-content/15" />
      <text
        :for={{x, y, digit} <- [{6.7, 9.6, "5"}, {29.3, 9.6, "3"}, {18, 20.9, "9"}, {6.7, 32.2, "1"}]}
        x={x}
        y={y}
        text-anchor="middle"
        font-size="9"
        font-weight="700"
        class="fill-octo-indigo"
      >
        {digit}
      </text>
    </svg>
    """
  end

  @doc "The path of this page in the language with the settings of the game in the given state."
  def settings_path(locale, state) do
    settings = %{
      players: state.needed,
      difficulty: state.difficulty,
      public: state.public,
      match: nil
    }

    settings_path(locale, settings, [])
  end

  # The path of this page in the language for the settings, with some of them changed
  defp settings_path(locale, settings, changes) do
    Locale.path(locale, ~p"/sudoku?#{query(settings, changes)}")
  end

  @doc """
  The path of the Change settings button of the game in the language, see
  `OctomoctoWeb.MatchPage.path/2`.
  """
  def match_path(locale, state), do: MatchPage.path(Locale.path(locale, ~p"/sudoku"), state)

  # The query of the page for the settings, with some of them changed
  defp query(settings, changes) do
    settings = Map.merge(settings, Map.new(changes))
    query = [players: settings.players, difficulty: settings.difficulty]

    # A public game has no param, so that most links stay short
    query = if settings.public, do: query, else: query ++ [visibility: "private"]
    if settings.match, do: query ++ [match: settings.match], else: query
  end

  defp difficulty_hint(difficulty) do
    dgettext("sudoku", "The puzzle starts with %{count} of 81 digits.",
      count: Puzzle.givens(difficulty)
    )
  end

  # True when the open game has the same settings as the new game
  defp same_settings?(game, settings) do
    game.players_needed == settings.players and game.settings.difficulty == settings.difficulty
  end

  @doc "The settings of a game in the list of public games."
  def game_summary(game), do: difficulty_name(game.settings.difficulty)

  defp difficulty_name("easy"), do: dgettext("sudoku", "Easy")
  defp difficulty_name("medium"), do: dgettext("sudoku", "Medium")
  defp difficulty_name("hard"), do: dgettext("sudoku", "Hard")
end
