defmodule OctomoctoWeb.WhackLive do
  @moduledoc """
  The settings page of Whack-a-Squid: the players and the visibility, with the
  public games and the results of the selected settings.
  """
  use OctomoctoWeb, :live_view

  on_mount {OctomoctoWeb.SiteBanners, "whack"}
  on_mount OctomoctoWeb.BestResults

  import OctomoctoWeb.SettingsComponents
  import OctomoctoWeb.GamePageComponents

  alias Octomocto.{Lobby, Whack}
  alias Octomocto.Whack.{Game, Store}
  alias OctomoctoWeb.SavedSettings

  def mount(_params, _session, socket) do
    if connected?(socket), do: Lobby.subscribe(Game)

    {:ok,
     socket
     |> assign([rules: rules()] ++ seo())
     |> assign_lobby(Lobby.entries(Game, Store))
     |> assign(watchers: Lobby.watchers(Game))
     |> assign_lobby_title(dgettext("whack", "Whack-a-Squid"))}
  end

  @doc "The title and the description of the Whack-a-Squid pages, for search engines."
  def seo do
    [
      page_title: dgettext("whack", "Whack-a-Squid: Tap Each Squid as Fast as You Can"),
      page_description:
        dgettext(
          "whack",
          "A whack-a-mole game in your browser: tap each squid as fast as you can — but don't make mistakes! Play alone or against a friend on one board."
        )
    ]
  end

  @settings_params ["players", "visibility"]

  def handle_params(params, uri, socket) do
    settings = SavedSettings.params(socket, "whack", params, @settings_params) |> settings()
    SavedSettings.save_change(socket, "whack", settings, query(settings, []))
    filter = %{"players" => settings.players}

    locale = socket.assigns.locale
    lobby? = socket.assigns.live_action == :lobby
    canonical_url = OctomoctoWeb.Endpoint.url() <> Locale.path(locale, ~p"/whack")

    {:noreply,
     assign(socket,
       settings: settings,
       # The lobby is a tab of the game page, so search engines get the game page
       canonical_url: canonical_url,
       alternate_urls: Locale.alternate_urls(uri, canonical_url, "whack", ~p"/whack"),
       # The other language keeps the settings of the New game tab
       languages:
         Locale.languages(
           "whack",
           locale,
           if(lobby?, do: ~p"/whack/lobby", else: ~p"/whack?#{query(settings, [])}")
         ),
       user_results: user_results(socket.assigns.current_scope, filter)
     )
     |> OctomoctoWeb.BestResults.assign_best(Whack, filter)
     |> OctomoctoWeb.ResultsPreview.assign_preview(:score)}
  end

  def handle_info({:lobby_changed, _game, id, entry}, socket) do
    {:noreply, assign_lobby(socket, Lobby.put_entry(socket.assigns.lobby, id, entry))}
  end

  # A watcher came or left, see `Octomocto.Lobby.watch/3`
  def handle_info(%Phoenix.Socket.Broadcast{event: "presence_diff"}, socket) do
    {:noreply, assign(socket, watchers: Lobby.watchers(Game))}
  end

  @doc """
  Starts a game for the number of players (1 or 2), and gives its id. See
  `OctomoctoWeb.NextGame`.
  """
  def create_default_game(players, public) do
    # Any player can start the next game, thus it has no creator (see
    # `Octomocto.Seats`)
    Whack.create_game(players, public, false)
  end

  def handle_event("new_game", _params, socket) do
    %{players: players, public: public} = socket.assigns.settings
    id = Whack.create_game(players, public)
    {:noreply, redirect(socket, to: Locale.path(socket.assigns.locale, ~p"/whack/#{id}"))}
  end

  # One player and a public game, when the params do not say otherwise
  defp settings(params) do
    players =
      case Integer.parse(params["players"] || "") do
        {n, ""} when n in 1..2 -> n
        _ -> 1
      end

    %{players: players, public: params["visibility"] != "private"}
  end

  defp assign_lobby(socket, entries) do
    assign(socket, lobby: entries, lobby_games: Lobby.games(entries))
  end

  # Nil for a guest
  defp user_results(%{user: _} = scope, filter), do: Whack.user_results(scope, filter)
  defp user_results(nil, _filter), do: nil

  defp rules do
    [
      dgettext(
        "whack",
        "For 45 seconds, squids come up from the holes. Tap a squid before it goes down again. A fast tap gives more points: 3, 2 or 1."
      ),
      dgettext(
        "whack",
        "Bombs come up from the holes too. Do not tap a bomb: you lose 3 points."
      ),
      dgettext("whack", "If you tap an empty hole, you lose 1 point."),
      dgettext(
        "whack",
        "With another player, you play on the same board. The squids are yours, and the octopi are for the other player."
      ),
      dgettext(
        "whack",
        "Do not tap an octopus: it goes down, and the other player gets its points."
      ),
      dgettext("whack", "The highest score wins."),
      dgettext(
        "whack",
        "The game is best on a phone or a tablet: there you can tap with more than one finger at the same time."
      )
    ]
  end

  defp lobby_icon(assigns) do
    ~H"""
    <div class="grid size-9 shrink-0 place-items-center rounded-xl bg-octo-indigo/10">
      <OctomoctoWeb.GameIcons.game_icon game="whack" class="size-6" />
    </div>
    """
  end

  @doc "The path of this page in the language with the settings of the game in the given state."
  def settings_path(locale, state) do
    settings_path(locale, %{players: state.needed, public: state.public}, [])
  end

  # The path of this page in the language for the settings, with some of them changed
  defp settings_path(locale, settings, changes) do
    Locale.path(locale, ~p"/whack?#{query(settings, changes)}")
  end

  defp players_hint(1), do: nil
  defp players_hint(_players), do: dgettext("whack", "The game starts when all players are in.")

  defp query(settings, changes) do
    settings = Map.merge(settings, Map.new(changes))
    query = [players: settings.players]
    if settings.public, do: query, else: query ++ [visibility: "private"]
  end

  defp same_settings?(game, settings), do: game.players_needed == settings.players

  @doc "The settings of a game in the list of public games."
  def game_summary(_game), do: dgettext("whack", "45 seconds")
end
