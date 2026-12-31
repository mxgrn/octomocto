defmodule OctomoctoWeb.PlayerLive do
  @moduledoc """
  The public profile page of a user or a guest, at `/players/:public_id`
  (see `Octomocto.Players`): the date of the first visit that the site
  saved, the games played in all, the games played in each game in the
  last 30 days (with a graph of the games per day), the time of the last
  finished game ("Online now" for a user that is online), and the numbers
  of followers and followed users of a user. Anyone can open it. A signed-in user can follow
  another user here (see `Octomocto.Friends`).

  The page shows the achievements that a user has (see
  `Octomocto.Achievements`). Only on the own profile, the player also sees
  the progress of the others and the games that are not finished yet. A
  guest sees the reached ones there too, with a link to create an account
  and claim them.
  """
  use OctomoctoWeb, :live_view

  on_mount {OctomoctoWeb.SiteBanners, nil}

  import OctomoctoWeb.AchievementComponents

  alias Octomocto.{Achievements, Friends, Players}
  alias OctomoctoWeb.{GameIcons, HomeLive, NotFoundError}

  # The number of days of the activity graphs (see `Octomocto.Players`)
  @days 30

  # The size of the view box of a sparkline
  @width 100
  @height 24

  def mount(%{"public_id" => id}, _session, socket) do
    profile = Players.profile(id) || raise NotFoundError

    # A user with a handle has the profile at the handle
    if profile.handle && id != profile.handle,
      do: {:ok, push_navigate(socket, to: ~p"/players/#{profile.handle}")},
      else: mount_profile(profile, socket)
  end

  defp mount_profile(profile, socket) do
    # Only the games played in the last 30 days, with their counts in these days
    games =
      HomeLive.games()
      |> Enum.filter(&Map.has_key?(profile.activity, &1.id))
      |> Enum.map(fn game ->
        days = Map.fetch!(profile.activity, game.id)
        game |> Map.put(:days, days) |> Map.put(:count, Enum.sum(days))
      end)
      |> Enum.sort_by(& &1.count, :desc)

    {:ok,
     socket
     |> assign(
       page_title: profile.name,
       noindex: true,
       profile: profile,
       public_id: profile.handle || profile.public_id,
       games: games,
       days: @days,
       last_day: Date.utc_today(),
       total: profile.games |> Map.values() |> Enum.sum()
     )
     |> assign_achievements()
     |> assign_follow()}
  end

  # Each achievement gets a `:state`: `:earned`, `:claimable` (a guest
  # reached it) or `:locked`. A locked Grand Tour on the own profile also
  # gets `:missing_games`.
  defp assign_achievements(socket) do
    %{profile: profile, guest_id: guest_id, guest_public_id: guest_public_id} = socket.assigns

    achievements =
      cond do
        profile.user_id && profile.user_id == viewer_id(socket) ->
          own_achievements(:user_id, profile.user_id, :earned)

        profile.guest && profile.public_id == guest_public_id ->
          own_achievements(:guest_id, guest_id, :claimable)

        profile.user_id ->
          earned = Achievements.earned(profile.user_id)

          for %{id: id} = achievement <- Achievements.all(),
              earned_at = earned[id],
              do: Map.merge(achievement, %{state: :earned, earned_at: earned_at})

        true ->
          []
      end

    assign(socket, :achievements, achievements)
  end

  defp own_achievements(field, id, reached_state) do
    %{achievements: achievements, missing: missing} = Achievements.progress(field, id)

    for achievement <- achievements do
      cond do
        achievement.earned_at ->
          Map.put(achievement, :state, reached_state)

        achievement.id == "grand-tour" ->
          missing_games = Enum.filter(HomeLive.games(), &(&1.id in missing))
          Map.merge(achievement, %{state: :locked, missing_games: missing_games})

        true ->
          Map.put(achievement, :state, :locked)
      end
    end
  end

  def handle_event("follow", _params, socket) do
    Friends.follow(viewer_id(socket), socket.assigns.profile.user_id)
    {:noreply, reload(socket)}
  end

  def handle_event("unfollow", _params, socket) do
    Friends.unfollow(viewer_id(socket), socket.assigns.profile.user_id)
    {:noreply, reload(socket)}
  end

  # A follow changes the count of followers
  defp reload(socket) do
    socket
    |> assign(:profile, Players.profile(socket.assigns.public_id))
    |> assign_follow()
  end

  # `follow` is nil when there is no Follow button: for a guest who looks,
  # for the profile of a guest, and for the user's own profile. Else it
  # tells if the user follows the player, if the player follows the user,
  # and if they are friends (both follow).
  defp assign_follow(socket) do
    viewer_id = viewer_id(socket)
    player_id = socket.assigns.profile.user_id

    follow =
      if viewer_id && player_id && viewer_id != player_id do
        following = Friends.following?(viewer_id, player_id)
        followed_by = Friends.following?(player_id, viewer_id)
        %{following: following, followed_by: followed_by, friends: following && followed_by}
      end

    assign(socket, :follow, follow)
  end

  defp viewer_id(socket) do
    case socket.assigns.current_scope do
      %{user: %{id: id}} -> id
      _ -> nil
    end
  end

  @doc """
  Renders a small line graph of the games per day, oldest first. Each graph
  has its own scale: the top is the most games in one of its days. So the
  graph shows the trend, and the bar next to it shows the size.

  A pointer on the graph shows a dot on the nearest day, and a label with
  the date and the number of games. On a touch screen, a tap or a slide of
  the finger does the same, and a tap outside the graph hides the label.
  """
  attr :id, :string, required: true
  attr :days, :list, required: true, doc: "the number of games in each day"
  attr :last_day, Date, required: true, doc: "the date of the last of the `days`"

  def sparkline(assigns) do
    count = length(assigns.days)
    most = max(Enum.max(assigns.days, fn -> 0 end), 1)

    points =
      assigns.days
      |> Enum.with_index()
      |> Enum.map_join(" ", fn {n, i} ->
        x = i * @width / max(count - 1, 1)
        # Keep the line inside the box, also at 0 and at the top
        y = @height - 1 - n / most * (@height - 2)
        "#{Float.round(x * 1.0, 2)},#{Float.round(y * 1.0, 2)}"
      end)

    total = Enum.sum(assigns.days)

    assigns =
      assign(assigns,
        line: points,
        area: "0,#{@height} #{points} #{@width},#{@height}",
        label: "#{total} #{if total == 1, do: "game", else: "games"} in the last #{count} days",
        view_box: "0 0 #{@width} #{@height}"
      )

    ~H"""
    <%!-- The `before:` makes the area for the pointer larger than the graph --%>
    <span
      id={@id}
      phx-hook=".Sparkline"
      data-counts={Enum.join(@days, " ")}
      data-last-day={@last_day}
      role="img"
      aria-label={@label}
      class="relative block h-6 w-20 shrink-0 touch-pan-y text-octo-indigo select-none before:absolute before:-inset-x-1.5 before:-inset-y-2 sm:w-28 dark:text-octo-indigo-light"
    >
      <svg
        viewBox={@view_box}
        preserveAspectRatio="none"
        aria-hidden="true"
        class="size-full overflow-visible"
      >
        <polygon points={@area} fill="currentColor" fill-opacity="0.12" />
        <polyline
          points={@line}
          fill="none"
          stroke="currentColor"
          stroke-width="1.5"
          stroke-linejoin="round"
          stroke-linecap="round"
          vector-effect="non-scaling-stroke"
        />
      </svg>
      <%!-- The hook puts this on a day, and writes the label --%>
      <span
        id={"#{@id}-day"}
        phx-update="ignore"
        hidden
        aria-hidden="true"
        class="pointer-events-none absolute z-20"
      >
        <span class="absolute size-2 -translate-1/2 rounded-full bg-current ring-2 ring-white dark:ring-base-100"></span>
        <span
          data-label
          class="absolute bottom-3 -translate-x-1/2 rounded-lg bg-white px-2.5 py-1.5 text-xs leading-snug whitespace-nowrap text-base-content/80 shadow-md ring-1 ring-base-content/10 dark:bg-base-300"
        ></span>
      </span>
    </span>
    <script :type={Phoenix.LiveView.ColocatedHook} name=".Sparkline">
      // The dates have no time zone, so they are read and shown in UTC
      const dateFormat = new Intl.DateTimeFormat("en-US", {
        weekday: "short", month: "short", day: "numeric", timeZone: "UTC"
      })

      export default {
        mounted() {
          this.day = this.el.querySelector("[phx-update=ignore]")
          this.x = null

          const show = e => this.show(e.clientX)
          this.el.addEventListener("pointerdown", show)
          this.el.addEventListener("pointermove", show)
          // A finger that goes up also leaves: then the label stays
          this.el.addEventListener("pointerleave", e => {
            if (e.pointerType !== "touch") this.hide()
          })
          // The finger scrolls the page
          this.el.addEventListener("pointercancel", () => this.hide())

          this.onOutside = e => {
            if (!this.el.contains(e.target)) this.hide()
          }
          document.addEventListener("pointerdown", this.onOutside)
        },
        // The counts can change below the pointer
        updated() {
          if (this.x !== null) this.show(this.x)
        },
        destroyed() {
          document.removeEventListener("pointerdown", this.onOutside)
        },
        show(x) {
          this.x = x
          const counts = this.el.dataset.counts.split(" ")
          const last = counts.length - 1
          const box = this.el.getBoundingClientRect()
          const place = Math.round((x - box.left) / box.width * last)
          const i = Math.min(Math.max(place, 0), last)

          const point = this.el.querySelector("polyline").points.getItem(i)
          const { width, height } = this.el.querySelector("svg").viewBox.baseVal
          this.day.style.left = `${point.x / width * 100}%`
          this.day.style.top = `${point.y / height * 100}%`

          const date = new Date(this.el.dataset.lastDay)
          date.setUTCDate(date.getUTCDate() - (last - i))
          const games = counts[i] === "1" ? "game" : "games"
          this.day.querySelector("[data-label]").textContent =
            `${dateFormat.format(date)}: ${counts[i]} ${games}`
          this.day.hidden = false
        },
        hide() {
          this.x = null
          this.day.hidden = true
        }
      }
    </script>
    """
  end

  @doc ~S|How long ago `time` was, before `now`, for example "5 minutes ago".|
  def ago(time, now \\ DateTime.utc_now()) do
    seconds = max(DateTime.diff(now, time), 0)

    cond do
      seconds < 60 -> "just now"
      seconds < 3600 -> plural(div(seconds, 60), "minute")
      seconds < 86_400 -> plural(div(seconds, 3600), "hour")
      seconds < 30 * 86_400 -> plural(div(seconds, 86_400), "day")
      seconds < 365 * 86_400 -> plural(div(seconds, 30 * 86_400), "month")
      true -> plural(div(seconds, 365 * 86_400), "year")
    end
  end

  defp plural(1, unit), do: "1 #{unit} ago"
  defp plural(n, unit), do: "#{n} #{unit}s ago"
end
