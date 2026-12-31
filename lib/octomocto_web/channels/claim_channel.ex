defmodule OctomoctoWeb.ClaimChannel do
  @moduledoc """
  The achievements that a guest reached with the game that ended a moment
  ago, for the result screen (`octo-sign-in` in `assets/js/sign_in.js`).
  There, they replace the call to sign in one time. Later, the guest finds
  them in the notifications and on the profile (see
  `Octomocto.Achievements.claims/1`).

  The topic is `"claims"`, with the `"locale"` of the page in the join
  params, as in `OctomoctoWeb.RatingChannel`. The guest is the guest of the
  socket. A user has nothing to claim, thus cannot join.

  The join reply has the `:texts`, one for each achievement, and the text
  of the `:link` to create an account. A game can save its results after
  the browser shows the result screen. So each time that the results of
  the guest are saved, the channel pushes the same as a `"claims"` event.
  """
  use Phoenix.Channel
  use Gettext, backend: OctomoctoWeb.Gettext

  alias Octomocto.{Achievements, Locales}

  # The result screen opens right after the end of the game
  @recent_s 10

  @impl true
  def join("claims", params, %{assigns: %{user_id: nil, guest_id: guest_id}} = socket)
      when guest_id != nil do
    Gettext.put_locale(OctomoctoWeb.Gettext, OctomoctoWeb.Locale.from_html_lang(params["locale"]))
    Locales.subscribe(nil, guest_id)
    {:ok, claims(guest_id), socket}
  end

  def join("claims", _params, _socket), do: {:error, %{reason: "not_found"}}

  @impl true
  def handle_info({:results_saved}, socket) do
    push(socket, "claims", claims(socket.assigns.guest_id))
    {:noreply, socket}
  end

  defp claims(guest_id) do
    since = DateTime.add(DateTime.utc_now(), -@recent_s, :second)

    %{
      texts:
        for %{name: name, earned_at: earned_at} <- Achievements.claims(guest_id),
            DateTime.after?(earned_at, since) do
          dgettext("notifications", "You earned the %{achievement} badge.", achievement: name)
        end,
      link: dgettext("notifications", "Create an account to claim it")
    }
  end
end
