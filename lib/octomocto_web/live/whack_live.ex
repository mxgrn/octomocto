defmodule OctomoctoWeb.WhackLive do
  @moduledoc """
  The settings page of Whack (alpha): the players and the visibility, with
  the public games and the results of the selected settings. The page is
  not on the front page and not in the sitemap.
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
     |> assign(page_title: "Whack (alpha)", noindex: true, rules: rules())
     |> assign_lobby(Lobby.entries(Game, Store))
     |> assign(watchers: Lobby.watchers(Game))
     |> assign_lobby_title("Whack")}
  end

  @settings_params ["players", "visibility"]

  def handle_params(params, _uri, socket) do
    settings = SavedSettings.params(socket, "whack", params, @settings_params) |> settings()
    SavedSettings.save_change(socket, "whack", settings, query(settings, []))
    filter = %{"players" => settings.players}

    {:noreply,
     assign(socket,
       settings: settings,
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

  def handle_event("new_game", _params, socket) do
    %{players: players, public: public} = socket.assigns.settings
    id = Whack.create_game(players, public)
    {:noreply, redirect(socket, to: ~p"/whack/#{id}")}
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
      "For 60 seconds, octopi come up from the holes. Tap an octopus before it goes down again. Each octopus is one point.",
      "Some of them hold a bomb. Do not tap these: a bomb takes 3 points.",
      "A tap on an empty hole takes 1 point.",
      "You always have 3 octopi on the board. When one goes away, a new one comes up. Thus the faster you tap, the more octopi you get.",
      "With another player, you play on the same board. The octopi are yours, and the squids are for the other player.",
      "In a game of 2 players, a fast tap gives more points: 3, 2 or 1.",
      "Do not tap a squid: it goes down, and the other player gets its points.",
      "The highest score wins.",
      "The game starts after a countdown, when all players are in."
    ]
  end

  defp lobby_icon(assigns) do
    ~H"""
    <div class="grid size-9 shrink-0 place-items-center rounded-xl bg-octo-indigo/10">
      <OctomoctoWeb.GameIcons.game_icon game="whack" class="size-6" />
    </div>
    """
  end

  @doc "The path of this page with the settings of the game in the given state."
  def settings_path(state) do
    ~p"/whack?#{query(%{players: state.needed, public: state.public}, [])}"
  end

  defp query(settings, changes) do
    settings = Map.merge(settings, Map.new(changes))
    query = [players: settings.players]
    if settings.public, do: query, else: query ++ [visibility: "private"]
  end

  defp same_settings?(game, settings), do: game.players_needed == settings.players

  @doc "The settings of a game in the list of public games."
  def game_summary(_game), do: "60 seconds"
end
