defmodule OctomoctoWeb.DailyHistoryLive do
  @moduledoc """
  The past daily challenges, at `/daily` and in each language, for example
  `/pt/daily`: a row for each day, the newest first, with the number of
  its players, its winner and the best result of the user or the guest of
  the page. A row opens the page of the day (see
  `OctomoctoWeb.DailyDayLive`). The challenge of today is not here: it is
  on the front page (see `OctomoctoWeb.DailyCard`).
  """
  use OctomoctoWeb, :live_view

  on_mount {OctomoctoWeb.SiteBanners, nil}

  import OctomoctoWeb.SettingsComponents,
    only: [format_time: 1, registered_mark: 1, result_name: 1, result_pill: 1]

  alias Octomocto.DailyChallenge
  alias OctomoctoWeb.{DailyCard, Locale}

  def mount(_params, _session, socket) do
    {:ok,
     socket
     |> assign(
       page_title: dgettext("home", "Past challenges"),
       noindex: true,
       languages: Locale.languages(:all, socket.assigns.locale, ~p"/daily"),
       empty?: true
     )
     |> stream_configure(:days, dom_id: &"daily-#{&1.day.date}")
     |> stream(:days, [])
     |> add_days([])}
  end

  def handle_event("more", _params, socket),
    do: {:noreply, add_days(socket, before: socket.assigns.oldest)}

  defp add_days(socket, opts) do
    days = DailyChallenge.history(socket.assigns.current_scope, socket.assigns[:guest_id], opts)

    socket
    |> stream(:days, days)
    |> update(:empty?, &(&1 and days == []))
    |> assign(
      more?: length(days) == DailyChallenge.history_size(),
      oldest: days != [] && List.last(days).day.date
    )
  end

  @doc "The date of a past challenge in the language of the page, for example \"Dec 21\" or \"Yesterday\"."
  def date_text(date) do
    if Date.diff(Date.utc_today(), date) == 1,
      do: dgettext("home", "Yesterday"),
      else: Locale.short_date(date)
  end
end
