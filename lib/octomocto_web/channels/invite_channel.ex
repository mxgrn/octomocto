defmodule OctomoctoWeb.InviteChannel do
  @moduledoc """
  The invites of the menu of a game page (`octo-game-menu` in
  `game_menu.js`). The topic is `"invites:<kind>:<game id>"`, with the
  kind of the game (an id in `OctomoctoWeb.HomeLive.games/0`, or a game in
  `@hidden_games`), and the `"locale"` of the page in the join params: its
  `lang` attribute (see `OctomoctoWeb.Locale.from_html_lang/1`).

  The join reply, and each `"update"` push after a change, has:

    * `:waiting` - true while the game waits for players (the menu shows
      no invites for a full game),
    * `:can_invite` - true for a signed-in player of a game that waits for
      players,
    * `:multiplayer` - true for a game for more than one player (the menu
      shows no invites for a single-player game),
    * `:guest` - true when the browser has no signed-in user,
    * `:friends` - the friends of the user who are online and not in the
      game, each with a `:status`: `"invite"` before an invite from this
      page, then `"invited"`, or `"declined"` when the friend clicked
      "Not now",
    * `:texts` - the texts of the menu in the locale of the page.

  The `"invite"` event with a `"friend_id"` sends a notice to the friend
  (see `Octomocto.Notices`), with a button that opens the game. A friend
  gets one invite from each page. The status stays until the page loads
  again, also when the invite expires. The notice has a `:reply_to` topic
  of this user and game, so that all pages of the user see the answer.
  """
  use Phoenix.Channel
  use Gettext, backend: OctomoctoWeb.Gettext

  alias Octomocto.{Accounts, Friends, Notices, OnlineUsers, Seats}
  alias OctomoctoWeb.HomeLive

  # How long an invite stays in the bar of the friend
  @invite_ms :timer.minutes(2)

  # The games with invites that are not on the front page (yet), by their
  # kind: the game module, its store and the name of the game
  @hidden_games %{"whack" => {Octomocto.Whack.Game, Octomocto.Whack.Store, "Whack"}}

  @impl true
  def join("invites:" <> topic, params, socket) do
    with [kind, id] <- String.split(topic, ":", parts: 2),
         {game, store, _} <- HomeLive.lobby_modules(kind) || @hidden_games[kind] do
      Gettext.put_locale(
        OctomoctoWeb.Gettext,
        OctomoctoWeb.Locale.from_html_lang(params["locale"])
      )

      user_id = socket.assigns.user_id
      friends = if user_id, do: Friends.friends(user_id), else: []

      if user_id do
        OnlineUsers.subscribe()
        Phoenix.PubSub.subscribe(Octomocto.PubSub, game.topic(id))
        Phoenix.PubSub.subscribe(Octomocto.PubSub, reply_topic(id, user_id))
      end

      socket =
        assign(socket, kind: kind, id: id, store: store, friends: friends, invited: %{})

      reply = menu(socket)
      {:ok, reply, assign(socket, last: reply)}
    else
      _ -> {:error, %{reason: "not_found"}}
    end
  end

  @impl true
  def handle_in("invite", %{"friend_id" => friend_id}, socket) do
    menu = menu(socket)

    if menu.can_invite and
         Enum.any?(menu.friends, &(&1.id == friend_id and &1.status == "invite")) do
      send_invite(socket, friend_id)
      invited = Map.put(socket.assigns.invited, friend_id, "invited")
      {:reply, :ok, socket |> assign(invited: invited) |> push_update()}
    else
      {:reply, :error, socket}
    end
  end

  # The friend clicked "Not now" in the notice of an invite of this page
  @impl true
  def handle_info({:notice_answered, "invite:" <> _, "later", {:user, friend_id}}, socket)
      when is_map_key(socket.assigns.invited, friend_id) do
    invited = Map.put(socket.assigns.invited, friend_id, "declined")
    {:noreply, socket |> assign(invited: invited) |> push_update()}
  end

  # A user came or left, or the game changed
  def handle_info(_message, socket), do: {:noreply, push_update(socket)}

  defp reply_topic(game_id, user_id), do: "invite_replies:#{game_id}:#{user_id}"

  defp push_update(socket) do
    menu = menu(socket)

    if menu == socket.assigns.last do
      socket
    else
      push(socket, "update", menu)
      assign(socket, last: menu)
    end
  end

  defp menu(%{assigns: assigns}) do
    state = assigns.store.read(assigns.id)

    in_game =
      if state, do: MapSet.new(Map.values(state.players), & &1.user_id), else: MapSet.new()

    online = OnlineUsers.activities(Enum.map(assigns.friends, & &1.id))

    friends =
      for friend <- assigns.friends,
          is_map_key(online, friend.id) and not MapSet.member?(in_game, friend.id) do
        %{
          id: friend.id,
          name: Accounts.public_name(friend),
          avatar_url: friend.avatar_url,
          status: Map.get(assigns.invited, friend.id, "invite")
        }
      end

    waiting = state != nil and not Seats.full?(state)

    %{
      waiting: waiting,
      can_invite: waiting and assigns.user_id != nil and MapSet.member?(in_game, assigns.user_id),
      multiplayer: state != nil and state.needed > 1,
      guest: assigns.user_id == nil,
      friends: Enum.sort_by(friends, &String.downcase(&1.name || "")),
      texts: texts()
    }
  end

  defp send_invite(%{assigns: assigns}, friend_id) do
    sender = Accounts.get_user!(assigns.user_id)
    name = Accounts.public_name(sender)
    game = game_name(assigns.kind)
    # In the language that the friend picked in the footer, else English
    locale = Accounts.get_user!(friend_id).preferred_locale || "en"

    {text, join, later} =
      Gettext.with_locale(OctomoctoWeb.Gettext, locale, fn ->
        {gettext("%{name} invites you to %{game}", name: name, game: game), gettext("Join"),
         gettext("Not now")}
      end)

    Notices.push({:user, friend_id}, %{
      id: "invite:#{assigns.id}:#{assigns.user_id}",
      text: text,
      avatar: %{url: sender.avatar_url, name: name},
      actions: [
        %{id: "join", label: join, href: "/#{assigns.kind}/#{assigns.id}"},
        %{id: "later", label: later, href: nil}
      ],
      expires_at: System.system_time(:millisecond) + @invite_ms,
      reply_to: reply_topic(assigns.id, assigns.user_id),
      sound: "invite"
    })
  end

  defp game_name(kind) do
    case Enum.find(HomeLive.games(), &(&1.id == kind)) do
      nil -> @hidden_games |> Map.fetch!(kind) |> elem(2)
      game -> game.name
    end
  end

  defp texts do
    %{
      invite_title: gettext("Invite a friend"),
      invite: gettext("Invite"),
      invited: gettext("Invited"),
      declined: gettext("Declined"),
      sign_in: gettext("Sign in to invite your friends."),
      no_friends: gettext("No friends online.")
    }
  end
end
