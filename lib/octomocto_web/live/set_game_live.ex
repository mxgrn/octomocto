defmodule OctomoctoWeb.SetGameLive do
  use OctomoctoWeb, :live_view

  on_mount {OctomoctoWeb.SiteBanners, "set"}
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

  alias Octomocto.{Lobby, SetGame}
  alias OctomoctoWeb.{MatchPage, SavedSettings, SetGameChannel}
  alias Octomocto.SetGame.{Deck, Game, Store}

  def mount(params, _session, socket) do
    # The settings of the next deal of a match, see `OctomoctoWeb.MatchPage`
    match = MatchPage.load(params["match"], socket, Game, SetGameChannel)
    MatchPage.subscribe(socket, match, Game)

    {:ok,
     socket
     |> assign([rules: rules(), match: match] ++ seo())
     |> assign_lobby(Lobby.entries(Game, Store))
     |> assign(watchers: Lobby.watchers(Game))
     |> assign_lobby_title(dgettext("set", "Set"))}
  end

  @doc "The title and the description of the Set pages, for search engines."
  def seo do
    [
      page_title: dgettext("set", "Set Card Game Online: Solo or Multiplayer"),
      page_description:
        dgettext(
          "set",
          "Play the Set card game online: find 3 cards where each feature is all the same or all different. Solo against the clock or race up to 3 friends. Free."
        )
    ]
  end

  # The params of the settings. Without them, the page shows the settings
  # that the user chose last.
  @settings_params ["players", "mode", "visibility"]

  def handle_params(params, uri, socket) do
    match = socket.assigns.match

    settings =
      socket |> settings_params(params, match) |> settings() |> Map.put(:match, match && match.id)

    SavedSettings.save_change(socket, "set", settings, query(%{settings | match: nil}, []))

    filter = %{"mode" => settings.mode, "players" => settings.players}

    locale = socket.assigns.locale
    lobby? = socket.assigns.live_action == :lobby
    path = if lobby?, do: ~p"/set/lobby", else: ~p"/set"
    canonical_url = OctomoctoWeb.Endpoint.url() <> Locale.path(locale, ~p"/set")

    {:noreply,
     assign(socket,
       settings: settings,
       # The lobby is a tab of the game page, so search engines get the game page
       canonical_url: canonical_url,
       alternate_urls: Locale.alternate_urls(uri, canonical_url, "set", ~p"/set"),
       # The other language keeps the settings of the New game tab
       languages:
         Locale.languages(
           "set",
           locale,
           if(lobby?, do: path, else: ~p"/set?#{query(settings, [])}")
         ),
       user_results: user_results(socket.assigns.current_scope, filter)
     )
     |> OctomoctoWeb.BestResults.assign_best(SetGame, filter)
     |> OctomoctoWeb.ResultsPreview.assign_preview(:elapsed_ms, lower_better: true)}
  end

  # A match has its own settings
  defp settings_params(socket, params, nil),
    do: SavedSettings.params(socket, "set", params, @settings_params)

  defp settings_params(_socket, params, %{settings: state} = match),
    do: MatchPage.params(params, match, %{"mode" => Map.get(state, :mode, "normal")})

  # The score of the match shows the changes of the players
  def handle_info({:set_state, state}, socket) do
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
    |> SetGame.create_game()
  end

  # The next deal of the match, in the same game
  def handle_event("new_game", _params, %{assigns: %{match: %{player_id: id} = match}} = socket)
      when is_binary(id) do
    settings = socket.assigns.settings

    MatchPage.start(Game, match, Map.take(settings, [:mode]))

    {:noreply, redirect(socket, to: Locale.path(socket.assigns.locale, ~p"/set/#{match.id}"))}
  end

  def handle_event("new_game", _params, socket) do
    id = SetGame.create_game(socket.assigns.settings)
    {:noreply, redirect(socket, to: Locale.path(socket.assigns.locale, ~p"/set/#{id}"))}
  end

  # One player, the normal mode and a public game, when the params do not
  # say otherwise
  defp settings(params) do
    players =
      case Integer.parse(params["players"] || "") do
        {n, ""} when n in 1..4 -> n
        _ -> 1
      end

    mode = if params["mode"] in Deck.modes(), do: params["mode"], else: "normal"

    %{players: players, mode: mode, public: params["visibility"] != "private", match: nil}
  end

  defp assign_lobby(socket, entries) do
    assign(socket, lobby: entries, lobby_games: Lobby.games(entries))
  end

  # Nil for a guest
  defp user_results(%{user: _} = scope, filter), do: SetGame.user_results(scope, filter)
  defp user_results(nil, _filter), do: nil

  defp rules do
    [
      dgettext(
        "set",
        "Each card has 4 features: the number of shapes (1, 2 or 3), the shape (diamond, oval or squiggle), the shading (solid, striped or open) and the color (red, green or purple)."
      ),
      dgettext(
        "set",
        "A set is 3 cards where each feature is the same on all 3 cards, or different on all 3 cards."
      ),
      dgettext(
        "set",
        "For example, 1 red solid diamond, 2 red striped ovals and 3 red open squiggles are a set: the color is the same on all cards, and the number, the shape and the shading are different on all cards."
      ),
      dgettext(
        "set",
        "Click 3 cards to claim a set. A correct set goes off the table, and new cards take its place. A wrong set changes nothing."
      ),
      dgettext(
        "set",
        "When the table has no set, 3 more cards come from the deck."
      ),
      dgettext(
        "set",
        "All players look at the same table. The first player who claims a set gets the point."
      ),
      dgettext(
        "set",
        "The game ends when the deck is empty and the table has no set. Alone, find all sets as fast as you can. With other players, find the most sets."
      ),
      dgettext(
        "set",
        "In the easy mode, the deck has only 27 cards. One feature is the same on all of them, for example the color. The game picks this feature and its value at random."
      )
    ]
  end

  attr :class, :string, default: nil

  # A small card with 3 purple diamonds, the icon of the game
  defp card_icon(assigns) do
    ~H"""
    <svg viewBox="0 0 48 32" class={@class} aria-hidden="true">
      <rect
        x="1"
        y="1"
        width="46"
        height="30"
        rx="5"
        class="fill-white stroke-base-content/15"
        stroke-width="1.5"
      />
      <path
        :for={x <- [14, 24, 34]}
        d={"M#{x} 7 L#{x + 4.5} 16 L#{x} 25 L#{x - 4.5} 16 Z"}
        fill="#7c3aed"
      />
    </svg>
    """
  end

  @doc "The path of this page in the language with the settings of the game in the given state."
  def settings_path(locale, state) do
    settings = %{
      players: state.needed,
      mode: Map.get(state, :mode, "normal"),
      public: state.public,
      match: nil
    }

    settings_path(locale, settings, [])
  end

  @doc """
  The path of the Change settings button of the game in the language, see
  `OctomoctoWeb.MatchPage.path/2`.
  """
  def match_path(locale, state) do
    if path = MatchPage.path(~p"/set", state), do: Locale.path(locale, path)
  end

  # The path of this page in the language for the settings, with some of them changed
  defp settings_path(locale, settings, changes) do
    Locale.path(locale, ~p"/set?#{query(settings, changes)}")
  end

  # The query of the page for the settings, with some of them changed
  defp query(settings, changes) do
    settings = Map.merge(settings, Map.new(changes))
    query = [players: settings.players, mode: settings.mode]

    # A public game has no param, so that most links stay short
    query = if settings.public, do: query, else: query ++ [visibility: "private"]
    if settings.match, do: query ++ [match: settings.match], else: query
  end

  # True when the open game has the same settings as the new game
  defp same_settings?(game, settings) do
    game.players_needed == settings.players and game.settings.mode == settings.mode
  end

  defp mode_hint("easy"), do: dgettext("set", "27 cards, one feature is the same.")
  defp mode_hint("normal"), do: dgettext("set", "All 81 cards.")

  defp mode_name("easy"), do: dgettext("set", "Easy")
  defp mode_name("normal"), do: dgettext("set", "Normal")

  defp players_hint(1), do: nil

  defp players_hint(_players),
    do:
      dgettext(
        "set",
        "All players race on the same table. The game starts when all players are in."
      )

  @doc "The settings of a game in the list of public games."
  def game_summary(game), do: mode_name(Map.get(game.settings, :mode, "normal"))
end
