defmodule OctomoctoWeb.DailyCard do
  @moduledoc """
  The card of the daily challenge (see `Octomocto.DailyChallenge`), on the
  front page and on the page of the game of the day. It shows the game of
  the day with its configuration, the best runs of the day, and the time
  until the next challenge (00:00 UTC).

  A LiveView uses the hook, and shows the card with `card/1`:

      on_mount OctomoctoWeb.DailyCard

      <OctomoctoWeb.DailyCard.card
        daily={@daily}
        locale={@locale}
      />

  The hook assigns `:daily`: the `:day` (the challenge), the `:name` of
  its game, the `:texts` of its configuration, and its `:standings` for
  the user or the guest of the page. The hook keeps it current: the list
  changes when a player finishes a run, and the challenge changes at the
  end of the day. It also handles the click of the Play button.

  The settings page of the game of the day gives the texts of its
  configuration (see `texts/1`).
  """
  use OctomoctoWeb, :html

  import Phoenix.LiveView, only: [attach_hook: 4, connected?: 1]

  import OctomoctoWeb.SettingsComponents,
    only: [format_time: 1, result_name: 1, result_pill: 1, result_row: 1]

  alias Octomocto.DailyChallenge
  alias OctomoctoWeb.{EnterGame, HomeLive, MemoryLive}

  def on_mount(:default, _params, _session, socket) do
    day = DailyChallenge.get()

    if connected?(socket) do
      DailyChallenge.subscribe()
      schedule_change(day)
    end

    {:cont,
     socket
     |> assign_daily(day)
     |> attach_hook(:daily_card, :handle_event, &handle_event/3)
     |> attach_hook(:daily_card, :handle_info, &handle_info/2)}
  end

  # The challenge can be new: the page was open at 00:00 UTC
  defp handle_event("play_daily", _params, socket) do
    day = DailyChallenge.get()
    id = DailyChallenge.start_game(day)
    {:halt, EnterGame.go(socket, game_path(socket.assigns.locale, day.game, id))}
  end

  defp handle_event(_event, _params, socket), do: {:cont, socket}

  # A player finished a run of the daily challenge
  defp handle_info({:daily_result, date}, socket) do
    if date == socket.assigns.daily.day.date,
      do: {:halt, assign_daily(socket, socket.assigns.daily.day)},
      else: {:halt, socket}
  end

  # The next day started in UTC
  defp handle_info(:daily_changed, socket) do
    day = DailyChallenge.get()
    schedule_change(day)
    {:halt, assign_daily(socket, day)}
  end

  defp handle_info(_message, socket), do: {:cont, socket}

  defp assign_daily(socket, day) do
    scope = socket.assigns.current_scope

    assign(socket, :daily, %{
      day: day,
      name: HomeLive.game_name(Enum.find(HomeLive.games(), &(&1.id == day.game))),
      texts: texts(day),
      standings: DailyChallenge.standings(day, scope, socket.assigns[:guest_id])
    })
  end

  # The texts of the card, by the game of the day. A new game of the
  # challenge needs a line here.
  defp texts(%{game: "memory", config: config}), do: MemoryLive.daily_card(config)

  # A little after the end of the day, so that the new day is there
  defp schedule_change(day) do
    ms = DateTime.diff(DailyChallenge.ends_at(day), DateTime.utc_now(), :millisecond)
    Process.send_after(self(), :daily_changed, max(ms, 0) + 1000)
  end

  # The page of the game, in the language when the game has translations
  defp game_path(locale, game, id) do
    path = "/#{game}/#{id}"
    if Locale.translated?(locale, game), do: Locale.path(locale, path), else: path
  end

  # The time until the challenge ends as hours, minutes and seconds, for
  # example "5:07:09". The browser counts it down.
  defp countdown(day) do
    left = day |> DailyChallenge.ends_at() |> DateTime.diff(DateTime.utc_now()) |> max(0)
    pad = &String.pad_leading(Integer.to_string(&1), 2, "0")
    "#{div(left, 3600)}:#{pad.(left |> div(60) |> rem(60))}:#{pad.(rem(left, 60))}"
  end

  attr :id, :string,
    default: "daily",
    doc: "the start of the DOM ids of the card, for a page that shows the card two times"

  attr :daily, :map, required: true, doc: "the `:daily` assign of the hook"
  attr :locale, :string, required: true
  attr :class, :any, default: nil

  def card(assigns) do
    assigns =
      assign(assigns,
        day: assigns.daily.day,
        texts: assigns.daily.texts,
        standings: assigns.daily.standings
      )

    ~H"""
    <section
      id={"#{@id}-challenge"}
      class={[
        "min-w-0 rounded-2xl bg-white p-5 shadow-sm ring-1 ring-base-content/10 dark:bg-base-100",
        @class
      ]}
    >
      <div class="mb-3 flex items-center justify-between gap-2">
        <h3 class="flex items-center gap-2 font-semibold">
          <.icon name="hero-calendar-days" class="size-4 text-octo-indigo" />
          {dgettext("home", "Daily challenge")}
        </h3>
        <%!-- The time until the next challenge, at 00:00 UTC --%>
        <span
          id={"#{@id}-countdown"}
          title={dgettext("home", "Time until the next challenge")}
          class="flex items-center gap-1 text-sm tabular-nums text-base-content/60"
        >
          <.icon name="hero-clock-mini" class="size-4 opacity-70" />
          <%!-- A new challenge has a new element, thus a new countdown --%>
          <time
            id={"#{@id}-countdown-#{@day.date}"}
            phx-hook=".Countdown"
            phx-update="ignore"
            data-ends-at={DateTime.to_unix(DailyChallenge.ends_at(@day), :millisecond)}
          >
            {countdown(@day)}
          </time>
        </span>
        <script :type={Phoenix.LiveView.ColocatedHook} name=".Countdown">
          export default {
            mounted() {
              const endsAt = Number(this.el.dataset.endsAt)
              const pad = number => String(number).padStart(2, "0")
              const tick = () => {
                const left = Math.max(0, Math.floor((endsAt - Date.now()) / 1000))
                const minutes = Math.floor(left / 60) % 60
                this.el.textContent = `${Math.floor(left / 3600)}:${pad(minutes)}:${pad(left % 60)}`
              }
              tick()
              this.timer = setInterval(tick, 1000)
            },
            destroyed() {
              clearInterval(this.timer)
            }
          }
        </script>
      </div>

      <div class="flex items-center gap-3">
        <img src={@texts.cover} alt="" class="size-12 shrink-0" />
        <div class="min-w-0 flex-1">
          <p class="flex flex-wrap items-center gap-x-2 gap-y-0.5 font-semibold text-octo-navy dark:text-base-content">
            <span id={"#{@id}-game"}>{@daily.name} · {@texts.title}</span>
            <span
              :if={@texts.hard}
              id={"#{@id}-hard"}
              class="rounded-full bg-octo-navy/10 px-2 py-0.5 text-[11px] leading-none font-semibold tracking-wide uppercase text-octo-navy/70 dark:bg-white/10 dark:text-base-content/70"
            >
              {dgettext("home", "Hard")}
            </span>
          </p>
          <p
            id={"#{@id}-settings"}
            class="text-sm text-octo-navy/60 dark:text-base-content/60"
          >
            <%!-- The lock: one more heart than the errors that the player can make.
                 The separator is text, the same as the separators in the details. --%>
            {@texts.details}
            <%= cond do %>
              <% @texts.max_errors == 0 -> %>
                {" · "}<span
                  id={"#{@id}-no-errors"}
                  class="font-semibold whitespace-nowrap text-octo-navy dark:text-base-content"
                >{dgettext("home", "No errors")}</span>
              <% @texts.max_errors != nil -> %>
                {" · "}
                <span
                  id={"#{@id}-hearts"}
                  role="img"
                  aria-label={errors_permitted(@texts.max_errors)}
                  title={errors_permitted(@texts.max_errors)}
                  class="tracking-wider text-rose-500"
                >
                  {String.duplicate("♥", @texts.max_errors + 1)}
                </span>
              <% true -> %>
            <% end %>
          </p>
        </div>
        <button
          id={"#{@id}-play"}
          type="button"
          phx-click="play_daily"
          data-enter-game={EnterGame.live?(game_path(@locale, @daily.day.game, "id"))}
          phx-disable-with={dgettext("home", "Play")}
          class="shrink-0 cursor-pointer rounded-full bg-octo-indigo px-5 py-2 text-sm font-semibold text-white shadow-sm transition hover:bg-octo-indigo/90 hover:shadow-md hover:shadow-octo-indigo/25 active:scale-95"
        >
          {dgettext("home", "Play")}
        </button>
      </div>

      <p
        :if={@standings.top == []}
        id={"#{@id}-empty"}
        class="mt-3 py-2 text-center text-sm text-base-content/50"
      >
        {dgettext("home", "No results today. Be the first!")}
      </p>
      <h4
        :if={@standings.top != []}
        id={"#{@id}-top"}
        class="mt-4 text-xs font-semibold text-base-content/50"
      >
        {dgettext("home", "Top 5")}
      </h4>
      <ol :if={@standings.top != []} id={"#{@id}-results"} class="-mx-2 mt-1 space-y-1">
        <.result_row
          :for={%{position: position, result: result, mine?: mine?} <- @standings.top}
          id={"#{@id}-result-#{position}"}
          data-mine={mine?}
        >
          <.result
            id={"#{@id}-result-#{position}"}
            position={position}
            result={result}
            note={@texts.note}
            mine={mine?}
          />
        </.result_row>
        <%!-- The player is below the top: a cut, then the line of the player --%>
        <li
          :if={@standings.mine}
          id={"#{@id}-cut"}
          aria-hidden="true"
          class="px-2 text-center leading-3 text-base-content/40"
        >
          ⋯
        </li>
        <.result_row :if={@standings.mine} id={"#{@id}-mine"} data-mine>
          <.result
            id={"#{@id}-mine"}
            position={@standings.mine.position}
            result={@standings.mine.result}
            note={@texts.note}
            mine
          />
        </.result_row>
      </ol>
    </section>
    """
  end

  defp errors_permitted(max_errors),
    do: dngettext("home", "%{count} error permitted", "%{count} errors permitted", max_errors)

  attr :id, :string, required: true, doc: "the DOM id of the row"
  attr :position, :integer, required: true

  attr :result, :map,
    required: true,
    doc: "a result with its user, its guest and its `:elapsed_ms`"

  attr :note, :map,
    required: true,
    doc: """
    a second value of the result from the game of the day, for example the
    accuracy: its `:title`, and `:text`, a function of the result. Nil for
    no value.
    """

  attr :mine, :boolean, default: false, doc: "true for the result of the player of the page"

  # A row of the list of the day, as a row of the Best results of a game.
  # The pill of the player of the page is amber.
  defp result(assigns) do
    ~H"""
    <span class="w-4 shrink-0 text-end tabular-nums text-base-content/40">{@position}</span>
    <span class="flex min-w-0 flex-1 items-center gap-1.5">
      <.player_link player={@result.user || @result.guest} class="truncate font-medium">
        {result_name(@result)}
      </.player_link>
      <%!-- A long name is cut, the mark always shows --%>
      <.registered_mark :if={@result.user} id={"#{@id}-registered"} />
    </span>
    <span
      :if={@note}
      id={"#{@id}-note"}
      class="w-12 text-end tabular-nums text-base-content/60"
      title={@note.title}
    >
      {@note.text.(@result)}
    </span>
    <.result_pill best={@mine}>{format_time(@result.elapsed_ms)}</.result_pill>
    """
  end

  attr :id, :string, required: true

  # The octopus of a registered player, with a tooltip. With a mouse, the
  # tooltip shows on hover, after a short delay. A touch screen has no
  # hover: there, a tap shows it, and a tap on it or outside it hides it.
  # The `before:` makes the area for the finger larger than the octopus.
  defp registered_mark(assigns) do
    ~H"""
    <button
      id={@id}
      type="button"
      aria-label={gettext("Registered player")}
      phx-click={JS.toggle_attribute({"data-open", "true"})}
      phx-click-away={JS.remove_attribute("data-open")}
      class="group/tip relative shrink-0 rounded-full before:absolute before:-inset-x-1.5 before:-inset-y-2 focus-visible:outline-2 focus-visible:outline-octo-indigo"
    >
      <OctomoctoWeb.PageHTML.mini_octopus class="size-4 text-zinc-600 dark:text-zinc-300" />
      <span
        aria-hidden="true"
        class="pointer-events-none absolute bottom-full left-1/2 z-20 mb-1.5 -translate-x-1/2 rounded-lg bg-white px-2.5 py-1.5 text-xs leading-snug whitespace-nowrap text-base-content/80 opacity-0 shadow-md ring-1 ring-base-content/10 transition group-hover/tip:opacity-100 group-hover/tip:delay-300 group-focus-visible/tip:opacity-100 [@media(hover:none)]:group-data-open/tip:opacity-100 dark:bg-base-300"
      >
        {gettext("Registered player")}
      </span>
    </button>
    """
  end
end
