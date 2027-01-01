defmodule OctomoctoWeb.MemoryLive do
  use OctomoctoWeb, :live_view

  on_mount {OctomoctoWeb.SiteBanners, "memory"}
  on_mount OctomoctoWeb.BestResults
  on_mount OctomoctoWeb.DailyCard

  # The same settings and result lists as on the Nimble Mosaic page
  import OctomoctoWeb.SettingsComponents,
    only: [
      preview_rows: 1,
      sparkline: 1,
      setting: 1,
      option: 1,
      setting_header: 1,
      score_list: 1,
      player_list: 1,
      result_note: 1,
      result_row: 1,
      result_pill: 1,
      format_time: 1,
      player_name: 1
    ]

  import OctomoctoWeb.GamePageComponents
  import OctomoctoWeb.CampaignComponents

  alias Octomocto.{GameSettings, Lobby, Memory}
  alias Octomocto.Memory.{Board, Campaign, Game, Store, Themes}
  alias OctomoctoWeb.{MemoryChannel, SavedSettings}

  def mount(params, _session, socket) do
    locale = socket.assigns.locale
    match = match(params["match"], socket)
    if connected?(socket) and !match, do: Lobby.subscribe(Game)

    if match && connected?(socket),
      do: Phoenix.PubSub.subscribe(Octomocto.PubSub, Game.topic(match.id))

    {:ok,
     socket
     |> assign(
       [
         canonical_url: OctomoctoWeb.Endpoint.url() <> Locale.path(locale, ~p"/memory"),
         themes:
           Themes.by_use(
             Memory.theme_counts(socket.assigns.current_scope, socket.assigns[:guest_id])
           ),
         rules: rules(),
         welcome: welcome(params),
         match: match
       ] ++ seo()
     )
     |> assign_lobby(Lobby.entries(Game, Store))
     |> assign(watchers: Lobby.watchers(Game))
     |> assign_lobby_title(dgettext("memory", "Memory"))}
  end

  @doc "The title and the description of the Memory pages, for search engines."
  def seo do
    [
      page_title: dgettext("memory", "Multiplayer Memory Card Game"),
      page_description:
        dgettext(
          "memory",
          "Play multiplayer Memory online with friends, or solo. Free, instant, no sign-up."
        )
    ]
  end

  @doc "The message for the people who come from the links on Pairs One, the old site of the game."
  def welcome(%{"utm_source" => "pairs.one"}),
    do:
      dgettext(
        "memory",
        "Pairs One is now Octomocto. Your favorite Memory game (improved!) plus more games to play."
      )

  def welcome(_params), do: nil

  # The params of the Free play tab. Without them, the page opens
  # the tab that the user or the guest used last.
  @settings_params ["theme", "set", "cards", "bombs", "players", "visibility", "match"]

  def handle_params(params, uri, %{assigns: %{live_action: :campaign}} = socket) do
    locale = socket.assigns.locale

    {:noreply,
     socket
     |> remember_tab("campaign")
     |> assign_seo_links(uri)
     |> assign(
       settings: settings(tab_params(socket)),
       languages: Locale.languages("memory", locale, ~p"/memory/campaign")
     )
     |> assign_campaign(params)}
  end

  # The public games, and the results of the settings of the Free play tab
  def handle_params(_params, uri, %{assigns: %{live_action: :lobby}} = socket) do
    locale = socket.assigns.locale

    {:noreply,
     socket
     |> remember_tab("lobby")
     |> assign_free_play(tab_params(socket))
     |> assign_seo_links(uri)
     |> assign(languages: Locale.languages("memory", locale, ~p"/memory/lobby"))}
  end

  def handle_params(params, uri, socket) do
    locale = socket.assigns.locale
    tab = SavedSettings.last_tab(socket, "memory")

    if tab in ["campaign", "lobby"] and not Enum.any?(@settings_params, &Map.has_key?(params, &1)) do
      {:noreply, push_patch(socket, to: Locale.path(locale, ~p"/memory/#{tab}"))}
    else
      new_socket =
        socket
        |> remember_tab("free")
        |> assign_free_play(saved_params(socket, params))
        |> assign_seo_links(uri)

      settings = new_socket.assigns.settings
      SavedSettings.save_change(socket, "memory", settings, query(settings, match: nil))
      {:noreply, new_socket}
    end
  end

  # The tabs and the settings are one page for search engines: the game
  # page. Only the game page itself has the hreflang links.
  defp assign_seo_links(socket, uri) do
    canonical_url =
      OctomoctoWeb.Endpoint.url() <> Locale.path(socket.assigns.locale, ~p"/memory")

    assign(socket,
      canonical_url: canonical_url,
      alternate_urls: Locale.alternate_urls(uri, canonical_url, "memory", ~p"/memory")
    )
  end

  # The settings that the user chose last, when the page
  # loads without settings. A match has its own settings.
  defp saved_params(%{assigns: %{match: nil}} = socket, params),
    do: SavedSettings.params(socket, "memory", params, @settings_params)

  defp saved_params(_socket, params), do: params

  # The Campaign and Lobby tabs keep the settings of the Free play tab, so
  # that its tab link goes back to them
  defp tab_params(%{assigns: %{settings: settings}}),
    do: SavedSettings.to_params(query(settings, match: nil))

  defp tab_params(socket), do: saved_params(socket, %{})

  defp remember_tab(socket, tab), do: SavedSettings.remember_tab(socket, "memory", tab)

  defp assign_free_play(socket, params) do
    match = socket.assigns.match
    settings = params |> match_params(match) |> settings() |> match_settings(match)
    filter = %{"set" => settings.set, "cards" => settings.cards, "players" => settings.players}
    # The results of the fields with bombs have them in the settings
    filter = if settings.bombs > 0, do: Map.put(filter, "bombs", settings.bombs), else: filter

    # The theme that the Random switch turns back to: the last chosen one,
    # else the first one
    last_theme =
      cond do
        settings.theme != "random" -> settings.theme
        last = socket.assigns[:last_theme] -> last
        true -> hd(socket.assigns.themes).name
      end

    assign(socket,
      settings: settings,
      last_theme: last_theme,
      # The other language keeps the settings
      languages:
        Locale.languages("memory", socket.assigns.locale, ~p"/memory?#{query(settings, [])}"),
      sizes: Board.sizes(settings.theme, settings.set),
      bomb_counts: Board.bomb_counts(settings.set, settings.cards),
      user_results: user_results(socket.assigns.current_scope, filter)
    )
    |> OctomoctoWeb.BestResults.assign_best(Memory, filter)
    |> OctomoctoWeb.ResultsPreview.assign_preview(:elapsed_ms, lower_better: true)
  end

  # The levels of the campaign with the progress of the user, the selected
  # level (`?level=`, else the next level to play) and the theme choice
  # (`?theme=`, else the saved choice, else "random"). A guest sees the
  # levels of a new player.
  defp assign_campaign(socket, params) do
    progress =
      case socket.assigns.current_scope do
        %{user: user} -> Campaign.progress(user.id)
        nil -> %{}
      end

    highest = Campaign.highest(progress)

    levels =
      Enum.map(Campaign.levels(), fn level ->
        run = progress[level.level]

        status =
          cond do
            run && run.completed_at -> :done
            level.level == highest + 1 -> :current
            true -> :locked
          end

        cleared = if run, do: run.best_cleared, else: 0

        Map.merge(level, %{
          status: status,
          cleared: cleared,
          percent: div(100 * cleared, level.cards)
        })
      end)

    selected =
      case Integer.parse(params["level"] || "") do
        {n, ""} when n in 1..length(levels)//1 -> n
        _ -> min(highest + 1, length(levels))
      end

    selected = Enum.at(levels, selected - 1)

    # The themes with enough images for the level, in the order of Free play
    names = selected |> Campaign.themes() |> MapSet.new(& &1.name)
    themes = Enum.filter(socket.assigns.themes, &(&1.name in names))

    # The choice stays in the links of the other levels. The level gives a
    # random theme for a theme that it cannot use, see `Campaign.pick_theme/2`.
    theme = campaign_theme(socket, params["theme"])
    level_theme = if theme in names, do: theme, else: "random"

    # The theme that the Random switch turns back to, as in Free play
    last = socket.assigns[:campaign][:last_theme]

    last_theme =
      cond do
        level_theme != "random" -> level_theme
        last in names -> last
        true -> hd(themes).name
      end

    assign(socket,
      campaign: %{
        levels: levels,
        selected: selected,
        highest: highest,
        themes: themes,
        theme: theme,
        level_theme: level_theme,
        last_theme: last_theme,
        leaderboard: Campaign.leaderboard()
      }
    )
  end

  # The theme choice of the campaign in the params, else the saved choice.
  # A new choice in the params is saved, once the page is connected.
  defp campaign_theme(socket, theme) do
    scope = socket.assigns.current_scope
    guest_id = socket.assigns[:guest_id]
    saved = GameSettings.get_value(scope, guest_id, "memory", "campaign_theme")

    cond do
      theme == "random" or Themes.visible?(theme) ->
        if connected?(socket) and theme != saved,
          do: GameSettings.put_value(scope, guest_id, "memory", "campaign_theme", theme)

        theme

      Themes.visible?(saved) ->
        saved

      true ->
        "random"
    end
  end

  def handle_info({:lobby_changed, _game, id, entry}, socket) do
    {:noreply, assign_lobby(socket, Lobby.put_entry(socket.assigns.lobby, id, entry))}
  end

  # A watcher came or left, see `Octomocto.Lobby.watch/3`
  def handle_info(%Phoenix.Socket.Broadcast{event: "presence_diff"}, socket) do
    {:noreply, assign(socket, watchers: Lobby.watchers(Game))}
  end

  # The score of the match shows the changes of the players
  def handle_info({:memory_state, state}, socket) do
    {:noreply, update(socket, :match, &%{&1 | state: state})}
  end

  # The players of the match go to the next game (see `OctomoctoWeb.NextGame`).
  # The settings page stays.
  def handle_info({:next_game, _id}, socket), do: {:noreply, socket}

  # The pill text of a row in the list of the highest levels
  defp highest_level_text(level) do
    if level == Campaign.count(),
      do: dngettext("memory", "All %{count} level", "All %{count} levels", level),
      else: dgettext("memory", "Level %{level}", level: level)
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
    |> Memory.create_game()
  end

  # The next field of the match, in the same game
  def handle_event("new_game", _params, %{assigns: %{match: %{player_id: player_id}}} = socket)
      when is_binary(player_id) do
    %{match: match, settings: settings, locale: locale} = socket.assigns
    # When the settings do not change (for example, the game stopped), the
    # game page shows the end screen again
    Memory.change_settings(
      match.id,
      player_id,
      Map.take(settings, [:theme, :set, :cards, :bombs])
    )

    {:noreply, push_navigate(socket, to: Locale.path(locale, ~p"/memory/#{match.id}"))}
  end

  def handle_event(
        "play_level",
        %{"level" => level},
        %{assigns: %{current_scope: %{user: user}}} = socket
      ) do
    with {n, ""} <- Integer.parse(level),
         {:ok, id} <- Campaign.start(user.id, n, socket.assigns.campaign.theme) do
      {:noreply, push_navigate(socket, to: Locale.path(socket.assigns.locale, ~p"/memory/#{id}"))}
    else
      _ -> {:noreply, socket}
    end
  end

  def handle_event("play_level", _params, socket), do: {:noreply, socket}

  def handle_event("new_game", _params, socket) do
    id = Memory.create_game(socket.assigns.settings)
    {:noreply, push_navigate(socket, to: Locale.path(socket.assigns.locale, ~p"/memory/#{id}"))}
  end

  # The slider gives the position of the size in the list of possible sizes,
  # so that each step of the slider is a possible number of cards
  def handle_event("cards", %{"index" => index}, socket) do
    %{sizes: sizes, settings: settings, locale: locale} = socket.assigns

    case Integer.parse(index) do
      {i, ""} when i in 0..(length(sizes) - 1)//1 ->
        {:noreply,
         push_patch(socket, to: settings_path(locale, settings, cards: Enum.at(sizes, i)))}

      _ ->
        {:noreply, socket}
    end
  end

  # A random theme, pairs, no bombs, one player and a public game, when
  # the params do not say otherwise. A number of cards that is not possible
  # changes to the nearest possible one, and a number of bombs to the
  # nearest smaller possible one. A local game (all players on one device)
  # needs 2 or more players: with one player, it is a private game.
  defp settings(params) do
    theme = if Themes.visible?(params["theme"]), do: params["theme"], else: "random"

    set = if params["set"] == "triplets", do: 3, else: 2

    cards =
      case Integer.parse(params["cards"] || "") do
        {n, ""} -> Board.nearest_size(theme, set, n)
        _ -> Board.nearest_size(theme, set, Board.default_cards(set))
      end

    bombs =
      case Integer.parse(params["bombs"] || "") do
        {n, ""} -> Board.bomb_counts(set, cards) |> Enum.filter(&(&1 <= n)) |> List.last(0)
        _ -> 0
      end

    players =
      case Integer.parse(params["players"] || "") do
        {n, ""} when n in 1..4 -> n
        _ -> 1
      end

    %{
      theme: theme,
      set: set,
      cards: cards,
      bombs: bombs,
      players: players,
      public: params["visibility"] not in ["private", "local"],
      local: params["visibility"] == "local" and players > 1,
      match: nil
    }
  end

  # The match of the page (`?match=<game id>`, see `Octomocto.Memory.Game`),
  # or nil: the `:id` of the game, the `:state` that its clients see, and
  # the `:player_id` of the player who changes the settings. The token of
  # the player is in the connect params (see app.js), so the page holds the
  # seat of the player only after the connect. Before the connect, the page
  # only shows the score.
  defp match(id, socket) when is_binary(id) do
    if connected?(socket) do
      token = get_connect_params(socket)["match_token"]

      with player_id when is_binary(player_id) <- MemoryChannel.player_id(id, token),
           {:ok, state} <- Memory.edit_settings(id, player_id) do
        %{id: id, player_id: player_id, state: state}
      else
        _ -> nil
      end
    else
      case Store.read(id) do
        %{needed: needed} = state when needed > 1 ->
          %{id: id, player_id: nil, state: Game.public(state)}

        _ ->
          nil
      end
    end
  end

  defp match(_id, _socket), do: nil

  # The settings of the game are the defaults of the match page, because
  # the link to the page has only the match
  defp match_params(params, nil), do: params

  defp match_params(params, %{state: state}) do
    Map.merge(
      %{
        "theme" => theme_choice(state),
        "set" => if(state.set == 3, do: "triplets", else: "pairs"),
        "cards" => Integer.to_string(length(state.cards)),
        "bombs" => Integer.to_string(state.bombs)
      },
      params
    )
  end

  # A match keeps its players and its visibility
  defp match_settings(settings, nil), do: settings

  defp match_settings(settings, %{id: id, state: state}),
    do: %{
      settings
      | players: state.players_needed,
        public: state.public,
        # A game on a node with older code has no `:local`
        local: Map.get(state, :local, false),
        match: id
    }

  defp assign_lobby(socket, entries) do
    assign(socket, lobby: entries, lobby_games: Lobby.games(entries))
  end

  # Nil for a guest
  defp user_results(%{user: _} = scope, filter), do: Memory.user_results(scope, filter)
  defp user_results(nil, _filter), do: nil

  defp rules do
    [
      dgettext(
        "memory",
        "Turn over 2 cards at a time (3 for triplets) to find the cards with the same image."
      ),
      dgettext(
        "memory",
        "If they match, you get a point for each card, and you go again. If not, the next player goes."
      ),
      dgettext(
        "memory",
        "Whoever has the most points wins. Alone, clear the field as fast as you can."
      )
    ]
  end

  attr :id, :string, required: true
  attr :patch, :string, default: nil, doc: "nil when the button does nothing"
  attr :icon, :string, required: true
  attr :label, :string, required: true

  # A round button that makes the number of cards smaller or larger
  defp step_button(assigns) do
    ~H"""
    <button
      :if={@patch}
      type="button"
      id={@id}
      phx-click={JS.patch(@patch)}
      aria-label={@label}
      class="grid size-9 cursor-pointer place-items-center rounded-full text-base-content/70 transition hover:bg-base-100 hover:text-base-content active:scale-90"
    >
      <.icon name={@icon} class="size-4" />
    </button>
    <span
      :if={!@patch}
      id={@id}
      aria-disabled="true"
      class="grid size-9 place-items-center rounded-full text-base-content/20"
    >
      <.icon name={@icon} class="size-4" />
    </span>
    """
  end

  attr :theme, :string, required: true, doc: "nil in the results from before the theme"

  # The cover card of the theme of a result, as in the list of public games
  defp result_theme(assigns) do
    assigns = assign(assigns, :theme, Themes.get(assigns.theme))

    ~H"""
    <img
      :if={@theme}
      src={~p"/images/memory/#{@theme.name}/#{Themes.cover(@theme.name)}"}
      alt=""
      title={theme_title(@theme)}
      class="size-9 shrink-0"
    />
    <span
      :if={!@theme}
      class="grid size-9 shrink-0 place-items-center rounded-lg bg-base-200 text-base-content/30"
    >
      <.icon name="hero-square-2-stack" class="size-5" />
    </span>
    """
  end

  @doc """
  The path of this page in the language with the settings of the game in
  the given state. For a game of the campaign, the map with its level.
  """
  def settings_path(locale, %{campaign: %{level: level, theme: theme}}),
    do: campaign_path(locale, level, theme)

  def settings_path(locale, state), do: settings_path(locale, state_settings(state), [])

  @doc "The path of the Campaign tab with the level and the theme choice selected."
  def campaign_path(locale, level, theme) do
    # "random" is in the query too: without a theme, the page uses the saved choice
    Locale.path(locale, ~p"/memory/campaign?#{[level: level, theme: theme]}")
  end

  @doc """
  The path of the Change settings button of the game in the given state.
  With 2 or more players, the page changes the settings of the next field
  of the match (see `Octomocto.Memory.Game`). The path has only the match,
  because the settings of the game can change after the page load.
  """
  def match_path(locale, %{needed: needed} = state) when needed > 1,
    do: Locale.path(locale, ~p"/memory?#{[match: state.id]}")

  def match_path(locale, state), do: settings_path(locale, state)

  defp state_settings(state) do
    %{
      theme: theme_choice(state),
      set: state.set,
      cards: state.size,
      # A state from before the bombs has no `:bombs`
      bombs: Map.get(state, :bombs, 0),
      players: state.needed,
      public: state.public,
      # A state from before the local games has no `:local`
      local: Map.get(state, :local, false),
      match: nil
    }
  end

  # The path of this page in the language for the settings, with some of them changed
  defp settings_path(locale, settings, changes) do
    Locale.path(locale, ~p"/memory?#{query(settings, changes)}")
  end

  # The query of the page for the settings, with some of them changed
  defp query(settings, changes) do
    settings = Map.merge(settings, Map.new(changes))

    query = [
      theme: settings.theme,
      set: if(settings.set == 3, do: "triplets", else: "pairs"),
      cards: settings.cards,
      players: settings.players
    ]

    # A field with no bombs has no param
    query = if settings.bombs > 0, do: query ++ [bombs: settings.bombs], else: query

    # A public game has no param, so that most links stay short
    query =
      case visibility(settings) do
        "public" -> query
        visibility -> query ++ [visibility: visibility]
      end

    if settings.match, do: query ++ [match: settings.match], else: query
  end

  # The selected option of the Visibility setting. A game of one player is
  # never local.
  defp visibility(%{local: true, players: players}) when players > 1, do: "local"
  defp visibility(%{public: true}), do: "public"
  defp visibility(_settings), do: "private"

  # The changes of the settings for an option of the Visibility setting. A
  # local game has 2 or more players.
  defp visibility_changes("local", settings),
    do: [public: false, local: true, players: max(settings.players, 2)]

  defp visibility_changes(value, _settings), do: [public: value == "public", local: false]

  # The theme choice of the game in the state: "random" when each new
  # field gets a random theme
  defp theme_choice(%{random_theme: true}), do: "random"
  defp theme_choice(state), do: state.theme

  @doc """
  The settings of a game in the list of public games. In a campaign game,
  the word "Campaign" is a link to the campaign page. A game of the daily
  challenge has its name first.
  """
  def game_summary(%{id: id, settings: settings}) do
    set =
      if settings.set == 3, do: dgettext("memory", "Triplets"), else: dgettext("memory", "Pairs")

    cards = dngettext("memory", "%{count} card", "%{count} cards", settings.cards)
    summary = "#{theme_title(Themes.get(settings.theme))} · #{set} · #{cards}"

    summary =
      if settings.bombs > 0,
        do:
          summary <>
            " · " <> dngettext("memory", "%{count} bomb", "%{count} bombs", settings.bombs),
        else: summary

    case settings do
      %{daily: true} ->
        dgettext("memory", "Daily challenge") <> " · " <> summary

      %{campaign: level} ->
        assigns = %{
          id: id,
          level: dgettext("memory", "Level %{level}", level: level),
          summary: summary,
          path: Locale.path(Gettext.get_locale(OctomoctoWeb.Gettext), ~p"/memory/campaign")
        }

        ~H"""
        <.link
          id={"lobby-campaign-#{@id}"}
          navigate={@path}
          class="text-octo-indigo transition hover:underline dark:text-octo-indigo-light"
        >{dgettext("memory", "Campaign")}</.link>
        · {@level} · {@summary}
        """

      _ ->
        summary
    end
  end

  @doc """
  The texts of the configuration of a day of the daily challenge (see
  `Octomocto.Memory.Daily`) for its card (`OctomoctoWeb.DailyCard`): the
  path of the `:cover` image, the `:title` of the theme, `:hard` for a
  hard theme, the `:details` of the field, and the lock `:max_errors`.
  The `:note` is the second value of each result in the list of the day:
  the accuracy, with its `:title` and the function `:text` of a result.
  """
  def daily_card(config) do
    theme = Themes.get(config["theme"])

    set =
      if config["set"] == 3, do: dgettext("memory", "Triplets"), else: dgettext("memory", "Pairs")

    cards = dngettext("memory", "%{count} card", "%{count} cards", config["cards"])

    bombs =
      if config["bombs"] > 0,
        do: [dngettext("memory", "%{count} bomb", "%{count} bombs", config["bombs"])],
        else: []

    %{
      cover: ~p"/images/memory/#{theme.name}/#{Themes.cover(theme.name)}",
      title: theme_title(theme),
      hard: theme[:hard] == true,
      details: Enum.join([cards, set | bombs], " · "),
      max_errors: config["max_errors"],
      # A finished run of a day with no errors permitted always has 100%
      note: if(config["max_errors"] != 0, do: accuracy_note())
    }
  end

  # The titles of the themes in `Themes`, for `mix gettext.extract`. A new
  # theme must be in the list too.
  @theme_titles [
    dgettext_noop("memory", "Sushi"),
    dgettext_noop("memory", "Food"),
    dgettext_noop("memory", "Desert"),
    dgettext_noop("memory", "Ocean"),
    dgettext_noop("memory", "Monsters"),
    dgettext_noop("memory", "Insects"),
    dgettext_noop("memory", "Eighties"),
    dgettext_noop("memory", "Spring"),
    dgettext_noop("memory", "Flowers"),
    dgettext_noop("memory", "Birds"),
    dgettext_noop("memory", "Pets"),
    dgettext_noop("memory", "Animals"),
    dgettext_noop("memory", "Fairy Tales"),
    dgettext_noop("memory", "Music"),
    dgettext_noop("memory", "Halloween"),
    dgettext_noop("memory", "Flags"),
    dgettext_noop("memory", "Cats"),
    dgettext_noop("memory", "Christmas 26"),
    dgettext_noop("memory", "Christmas 27"),
    dgettext_noop("memory", "Children's Day"),
    dgettext_noop("memory", "Valentine's Day"),
    dgettext_noop("memory", "Snowflakes"),
    dgettext_noop("memory", "Butterflies"),
    dgettext_noop("memory", "Japan"),
    dgettext_noop("memory", "Winter"),
    dgettext_noop("memory", "Summer"),
    dgettext_noop("memory", "Autumn")
  ]

  @doc "The title of a theme in the language of the page."
  def theme_title(%{title: title}) when title in @theme_titles,
    do: Gettext.dgettext(OctomoctoWeb.Gettext, "memory", title)

  # The accuracy as the `:note` of a result, see `result_note/1`
  defp accuracy_note, do: %{title: dgettext("memory", "Accuracy"), text: &format_accuracy/1}

  @doc "Shows the accuracy of a player or a result, for example \"92%\", or \"—\" when it has none."
  def format_accuracy(player) do
    case Memory.accuracy(player) do
      nil -> "—"
      percent -> "#{percent}%"
    end
  end

  attr :themes, :list, required: true
  attr :theme, :string, required: true, doc: "the name of the chosen theme, or \"random\""
  attr :last_theme, :string, required: true, doc: "the theme that the Random switch turns back to"
  attr :path, :any, required: true, doc: "a function that gives the path for a theme choice"

  # The theme choice of Free play and of the campaign. Random is a switch
  # next to the header, out of the grid, so that it does not look like a
  # theme. The game picks the theme when it starts, and again for each new
  # field. When the switch is on, the themes are hidden. Off, it goes back
  # to the last chosen theme. All choices are buttons and not links (see
  # `OctomoctoWeb.SettingsComponents.option/1`).
  defp theme_picker(assigns) do
    ~H"""
    <div
      id="theme-picker"
      class="rounded-2xl bg-white p-5 shadow-sm ring-1 ring-base-content/10 dark:bg-base-100"
    >
      <div class="flex items-center justify-between gap-2">
        <.setting_header label={dgettext("memory", "Theme")} icon="hero-swatch" />
        <button
          type="button"
          id="theme-random"
          phx-click={JS.patch(@path.(if(@theme == "random", do: @last_theme, else: "random")))}
          role="switch"
          aria-checked={to_string(@theme == "random")}
          class="group flex cursor-pointer items-center gap-2 text-sm font-medium text-base-content/70 transition hover:text-base-content"
        >
          <img
            src={~p"/images/memory/random.svg"}
            alt=""
            class="size-6 transition duration-300 group-hover:scale-110 group-hover:-rotate-12"
          />
          {dgettext("memory", "Random")}
          <span class={[
            "relative h-6 w-10 shrink-0 rounded-full transition-colors duration-200",
            if(@theme == "random",
              do: "bg-octo-indigo",
              else: "bg-base-content/20 group-hover:bg-base-content/30"
            )
          ]}>
            <span class={[
              "absolute top-0.5 start-0.5 size-5 rounded-full bg-white shadow-sm transition-transform duration-200 ease-out group-active:scale-90",
              @theme == "random" && "translate-x-4 rtl:-translate-x-4"
            ]} />
          </span>
        </button>
      </div>
      <p
        :if={@theme == "random"}
        id="theme-random-hint"
        class="mt-1.5 text-start text-xs text-base-content/50"
      >
        {dgettext("memory", "A new theme for each game.")}
      </p>
      <div :if={@theme != "random"} class="memory-themes-box">
        <div id="memory-themes" class="memory-themes grid">
          <button
            :for={theme <- @themes}
            type="button"
            id={"theme-#{theme.name}"}
            phx-click={JS.patch(@path.(theme.name))}
            aria-current={@theme == theme.name && "true"}
            class={[
              "group relative flex flex-col items-center gap-1 rounded-xl p-1.5 transition",
              if(@theme == theme.name,
                do:
                  "cursor-default bg-octo-mist ring-2 ring-octo-indigo dark:bg-octo-indigo-light/10",
                else:
                  "cursor-pointer ring-1 ring-base-content/5 hover:bg-base-200 hover:ring-base-content/15"
              )
            ]}
          >
            <%!-- The badges are one below the other at the top end corner --%>
            <span class="absolute -top-1.5 -end-1.5 z-10 flex flex-col items-end gap-0.5">
              <span
                :if={theme[:new]}
                id={"theme-#{theme.name}-new"}
                class="rounded-full bg-octo-orange px-1.5 py-0.5 text-[10px] font-semibold uppercase leading-none tracking-wide text-white shadow-sm"
              >
                New
              </span>
              <span
                :if={theme[:hard]}
                id={"theme-#{theme.name}-hard"}
                class="rounded-full bg-slate-600 px-1.5 py-0.5 text-[10px] font-semibold uppercase leading-none text-white shadow-sm dark:bg-slate-500"
              >
                {dgettext("memory", "Hard")}
              </span>
            </span>
            <img
              src={~p"/images/memory/#{theme.name}/#{Themes.cover(theme.name)}"}
              alt=""
              class="h-18 w-full object-contain p-1 transition group-hover:scale-105"
            />
            <span
              id={"theme-#{theme.name}-title"}
              class="line-clamp-2 w-full hyphens-auto break-words text-xs text-base-content/70"
            >
              {theme_title(theme)}
            </span>
          </button>
        </div>
      </div>
    </div>
    """
  end

  attr :level, :map, required: true
  attr :highest, :integer, required: true

  # The selected level: its grid and the Play button. It stays at the
  # bottom of the screen while the map does not fit, so that the Play
  # button is always in view.
  defp level_card(assigns) do
    {columns, rows, gaps} = preview_layout(assigns.level.cards)
    assigns = assign(assigns, columns: columns, places: columns * rows, gaps: gaps)

    ~H"""
    <div
      id="level-card"
      class="sticky bottom-3 z-10 flex w-full flex-wrap items-center gap-x-5 gap-y-4 rounded-2xl bg-white p-5 text-start shadow-lg ring-1 ring-base-content/10 dark:bg-base-100"
    >
      <div
        class="grid shrink-0 gap-0.5"
        style={"grid-template-columns: repeat(#{@columns}, 0.375rem)"}
        aria-hidden="true"
      >
        <span
          :for={place <- 1..@places}
          class={[
            "h-2 rounded-[2px]",
            (@gaps > 0 and place == div(@places, 2) + 1) && "invisible",
            if(@level.status == :locked, do: "bg-base-content/15", else: "bg-octo-indigo")
          ]}
        />
      </div>
      <div class="min-w-40 flex-1">
        <h3 id="level-card-title" class="flex items-center gap-1.5 font-semibold">
          {dgettext("memory", "Level %{level}", level: @level.level)}
          <.icon
            :if={@level.status == :done}
            name="hero-check-circle-mini"
            class="size-5 text-octo-indigo"
          />
        </h3>
        <p class="text-sm text-base-content/60">
          {dngettext("memory", "%{count} card", "%{count} cards", @level.cards)} · {if @level.set == 2,
            do: dgettext("memory", "Pairs"),
            else: dgettext("memory", "Triplets")}
          <span :if={@level.status == :current and @level.cleared > 0}>
            · {dgettext("memory", "best: %{cleared} of %{cards} cleared",
              cleared: @level.cleared,
              cards: @level.cards
            )}
          </span>
        </p>
      </div>
      <%= if @level.status == :locked do %>
        <p id="level-locked" class="flex items-center gap-1.5 text-sm text-base-content/60">
          <.icon name="hero-lock-closed-mini" class="size-4" />
          {dgettext("memory", "Finish level %{level} with no errors first.", level: @highest + 1)}
        </p>
      <% else %>
        <div class="flex flex-wrap items-center gap-3">
          <button
            id="play-level"
            type="button"
            phx-click="play_level"
            data-enter-game
            phx-value-level={@level.level}
            phx-disable-with={dgettext("memory", "Starting...")}
            class="flex cursor-pointer items-center gap-1.5 rounded-full bg-octo-indigo px-6 py-2.5 font-medium text-white shadow-lg shadow-octo-indigo/25 transition hover:bg-octo-indigo/90 hover:shadow-xl"
          >
            <%= cond do %>
              <% @level.status == :done -> %>
                {dgettext("memory", "Play again")}
              <% @level.cleared > 0 -> %>
                {dgettext("memory", "Try again")}
              <% true -> %>
                {dgettext("memory", "Play")}
            <% end %>
            <.icon name="hero-play-mini" class="size-4" />
          </button>
        </div>
      <% end %>
    </div>
    """
  end

  # The grid of the level card: a full grid that is wider than tall, as
  # square as possible
  defp preview_layout(cards) do
    cards
    |> Board.layouts()
    |> Enum.filter(fn {columns, rows, _gaps} -> columns >= rows end)
    |> Enum.min_by(fn {columns, rows, gaps} -> {gaps, columns - rows} end)
  end

  # The possible size before (-1) or after (1) the current one, or nil
  defp step_size(sizes, cards, -1), do: sizes |> Enum.filter(&(&1 < cards)) |> List.last()
  defp step_size(sizes, cards, 1), do: Enum.find(sizes, &(&1 > cards))
end
