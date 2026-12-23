defmodule OctomoctoWeb.DailyDayLive do
  @moduledoc """
  One past daily challenge, at `/daily/2026-12-21` and in each language: its
  configuration and the final list with all its players. The arrows go to
  the days before and after it. The page is only for a past day: the
  challenge of today is on the front page (see `OctomoctoWeb.DailyCard`).
  There is no Play button, because the list of the day is final.
  """
  use OctomoctoWeb, :live_view

  on_mount {OctomoctoWeb.SiteBanners, nil}

  import OctomoctoWeb.DailyHistoryLive, only: [date_text: 1]

  alias Octomocto.DailyChallenge
  alias OctomoctoWeb.{DailyCard, Locale, NotFoundError}

  def mount(_params, _session, socket) do
    {:ok,
     socket
     |> assign(noindex: true)
     |> stream_configure(:results, dom_id: &"daily-day-result-#{&1.position}")}
  end

  def handle_params(%{"date" => date}, _uri, socket) do
    day = past_day(date) || raise NotFoundError
    {previous, next} = DailyChallenge.neighbors(day)
    results = DailyChallenge.results(day, socket.assigns.current_scope, socket.assigns[:guest_id])

    {:noreply,
     socket
     |> assign(
       page_title: "#{dgettext("home", "Daily challenge")} · #{Locale.short_date(day.date)}",
       languages: Locale.languages(:all, socket.assigns.locale, "/daily/#{day.date}"),
       day: day,
       name: DailyCard.game_name(day),
       texts: DailyCard.texts(day),
       previous: previous,
       next: next,
       empty?: results == []
     )
     |> stream(:results, results, reset: true)}
  end

  defp past_day(date) do
    case Date.from_iso8601(date) do
      {:ok, date} -> DailyChallenge.get_past(date)
      {:error, _reason} -> nil
    end
  end

  attr :id, :string, required: true
  attr :date, :any, required: true, doc: "the date of the day, or nil for no arrow"
  attr :locale, :string, required: true
  attr :icon, :string, required: true
  attr :label, :string, required: true

  # An arrow to a different day. With no such day, its place stays empty, so
  # that the date does not move.
  defp arrow(assigns) do
    ~H"""
    <.link
      :if={@date}
      id={@id}
      patch={Locale.path(@locale, "/daily/#{@date}")}
      aria-label={@label}
      title={@label}
      class="flex size-10 items-center justify-center rounded-full text-base-content/60 transition-colors hover:bg-base-content/5 hover:text-octo-indigo dark:hover:text-octo-indigo-light"
    >
      <.icon name={@icon} class="size-5 rtl:rotate-180" />
    </.link>
    <span :if={!@date} class="size-10" />
    """
  end
end
