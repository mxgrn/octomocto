defmodule OctomoctoWeb.EnterGame do
  @moduledoc """
  The entry to the page of a game (`/<game>/:id`) from a LiveView page.

  The page of some games is a LiveView (see `OctomoctoWeb.MemoryGameLive`):
  the browser enters it without a page load. It is faster, and the sounds
  work at once: Safari blocks them after each page load until a tap. The
  page of each other game is a controller page, with a page load. The
  router tells which one it is.

  Only for the entry: a game page is always left with a page load (see
  `assets/js/live_game.js`).
  """
  alias OctomoctoWeb.Locale

  @doc """
  The attribute of a `<.link>` to the path of a game:

      <.link {EnterGame.link(path)}>

  An element that enters a game without a page load has `data-enter-game`:
  a tap on it opens the socket of the game while the browser gets the page
  (see `assets/js/game_socket.js`).
  """
  def link(path) do
    if live?(path), do: [navigate: path, "data-enter-game": true], else: [href: path]
  end

  @doc "Is the page of the path a LiveView? If not, the entry is a page load."
  def live?(path), do: live_session(path) != nil

  @doc "Sends the page of the socket to the path of a game."
  def go(socket, path) do
    if live_session(path) == page_session(socket),
      do: Phoenix.LiveView.push_navigate(socket, to: path),
      else: Phoenix.LiveView.redirect(socket, to: path)
  end

  # A navigation without a page load works only in one live session. The
  # pages of a language are in the live session of its front page.
  defp page_session(socket), do: live_session(Locale.path(socket.assigns.locale, "/"))

  # The live session of the page, or nil for a controller page
  defp live_session(path) do
    host = OctomoctoWeb.Endpoint.host()

    case Phoenix.Router.route_info(OctomoctoWeb.Router, "GET", URI.parse(path).path, host) do
      %{phoenix_live_view: {_view, _action, _opts, %{name: name}}} -> name
      _route -> nil
    end
  end
end
