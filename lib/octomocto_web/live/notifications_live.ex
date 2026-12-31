defmodule OctomoctoWeb.NotificationsLive do
  @moduledoc """
  The notifications of the user or the guest, at `/notifications` and in
  each language, for example `/pt/notifications` (see
  `Octomocto.Notifications`). When the page opens, all notifications are
  read and the dot in the header goes away. The ones that were unread stay
  marked on the page until the next visit.

  A follow notification has a "Follow back" button, or "Following" when
  the user already follows the follower. A lost first place, and a better
  result of a user whom the user follows, have a "Win it back" link to the
  settings page of the game with the settings of the Best results (see
  `OctomoctoWeb.BestResults.path/2`). An achievement of a user links to the
  profile.

  A guest gets only the broadcasts, the achievements to claim (with a link
  to create an account), and a link to sign in. The session of
  the guest keeps the read state (see `OctomoctoWeb.UnreadNotifications`).
  """
  use OctomoctoWeb, :live_view

  on_mount {OctomoctoWeb.SiteBanners, nil}

  import OctomoctoWeb.AchievementComponents

  alias Octomocto.{Accounts, Achievements, Friends, Notifications}
  alias Octomocto.Notifications.{Broadcast, Notification}
  alias OctomoctoWeb.{BestResults, HomeLive, Locale, SiteBanners, UnreadNotifications}

  # The plug of the route marked the broadcasts read (see
  # `UnreadNotifications.mark_guest_seen/2`)
  def mount(_params, session, %{assigns: %{current_scope: nil}} = socket) do
    notifications =
      case UnreadNotifications.first_visit(session) do
        nil ->
          []

        first_visit ->
          guest_id = UnreadNotifications.claiming_guest_id(socket.assigns, session)
          Notifications.guest_list(first_visit, guest_id)
      end

    {:ok,
     socket
     |> assign(
       page_title: gettext("Notifications"),
       noindex: true,
       languages: languages(socket),
       seen_at: UnreadNotifications.seen_before(session),
       followed_ids: MapSet.new(),
       empty?: notifications == []
     )
     |> stream_notifications(notifications)}
  end

  def mount(_params, _session, socket) do
    user_id = socket.assigns.current_scope.user.id

    # The first render does not mark them, so that the connected render
    # still knows which ones are new
    seen_at =
      if connected?(socket),
        do: Notifications.mark_seen(user_id),
        else: socket.assigns.current_scope.user.notifications_seen_at

    notifications = Notifications.list(user_id)

    # This page reads them all, so the header shows no dot from the first
    # render. The event comes after the count that the hook sends on connect.
    socket =
      socket
      |> update(:current_scope, &%{&1 | unread_notifications: 0})
      |> push_event("unread-notifications", %{count: 0})

    {:ok,
     socket
     |> assign(
       page_title: gettext("Notifications"),
       noindex: true,
       languages: languages(socket),
       seen_at: seen_at,
       followed_ids: MapSet.new(Friends.followed_ids(user_id)),
       empty?: notifications == []
     )
     |> stream_notifications(notifications)}
  end

  # The page has no hreflang links, because search engines do not index it
  defp languages(socket),
    do: Locale.languages(:all, socket.assigns.locale, ~p"/notifications")

  defp stream_notifications(socket, notifications) do
    socket
    |> stream_configure(:notifications, dom_id: &dom_id/1)
    |> stream(:notifications, notifications)
  end

  defp dom_id(%Notification{kind: :lost_top, id: id}), do: "notifications-lost-top-#{id}"
  defp dom_id(%Notification{kind: :passed, id: id}), do: "notifications-passed-#{id}"

  # A guest and a user have each achievement one time, and the one of a
  # guest has no row
  defp dom_id(%Notification{kind: :achievement, achievement: achievement}),
    do: "notifications-#{achievement}"

  defp dom_id(%Notification{id: id}), do: "notifications-follow-#{id}"
  defp dom_id(%Broadcast{id: id}), do: "notifications-broadcast-#{id}"

  def handle_event("follow_back", %{"id" => id}, socket) do
    me = socket.assigns.current_scope.user.id

    notification =
      Enum.find(Notifications.list(me), &(match?(%Notification{}, &1) and to_string(&1.id) == id))

    if notification do
      Friends.follow(me, notification.actor_id)

      {:noreply,
       socket
       |> update(:followed_ids, &MapSet.put(&1, notification.actor_id))
       |> stream_insert(:notifications, notification)}
    else
      {:noreply, socket}
    end
  end

  defp new?(_notification, nil), do: true

  defp new?(notification, seen_at),
    do: DateTime.compare(notification.inserted_at, seen_at) == :gt

  @doc """
  A short time from now in the language of the process: "now", "5m",
  "3h", "2d", or a date.
  """
  def ago(time, now \\ DateTime.utc_now()) do
    seconds = DateTime.diff(now, time)

    cond do
      seconds < 60 -> dgettext("notifications", "now")
      seconds < 3600 -> dgettext("notifications", "%{count}m", count: div(seconds, 60))
      seconds < 86_400 -> dgettext("notifications", "%{count}h", count: div(seconds, 3600))
      seconds < 7 * 86_400 -> dgettext("notifications", "%{count}d", count: div(seconds, 86_400))
      true -> Locale.short_date(time)
    end
  end

  attr :actor, :map, required: true

  defp avatar(assigns) do
    ~H"""
    <.link navigate={~p"/players/#{profile_id(@actor)}"} class="shrink-0">
      <img
        :if={@actor.avatar_url}
        src={@actor.avatar_url}
        alt=""
        class="size-10 rounded-full object-cover"
      />
      <span
        :if={!@actor.avatar_url}
        class="flex size-10 items-center justify-center rounded-full bg-octo-indigo/10 font-semibold text-octo-indigo dark:bg-octo-indigo-light/15 dark:text-octo-indigo-light"
      >
        {String.first(name(@actor)) |> String.upcase()}
      </span>
    </.link>
    """
  end

  # In the language of the page, when the game has translations
  defp game_name(game),
    do: HomeLive.games() |> Enum.find(&(&1.id == game)) |> HomeLive.game_name()

  defp result_text(%Notification{kind: :lost_top, game: game}),
    do: dgettext("notifications", "took your #1 place in %{game}", game: game_name(game))

  defp result_text(%Notification{kind: :passed, game: game}),
    do: dgettext("notifications", "beat your best in %{game}", game: game_name(game))

  defp claim_path(locale), do: Locale.path(locale, ~p"/signin?claim=true")

  defp achievement_name(%Notification{achievement: id}), do: Achievements.get(id).name

  # In the language of the page, when the game has translations
  defp game_path(%Notification{game: game, settings: settings}, locale),
    do: Locale.game_path(locale, %{id: game, path: BestResults.path(game, settings)})

  defp name(user), do: Accounts.public_name(user) || dgettext("notifications", "Someone")

  defp broadcast_html(broadcast),
    do: Phoenix.HTML.raw(SiteBanners.to_html(Notifications.localized_text(broadcast)))
end
