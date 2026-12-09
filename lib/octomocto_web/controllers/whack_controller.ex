defmodule OctomoctoWeb.WhackController do
  use OctomoctoWeb, :controller

  alias Octomocto.Whack.Store
  alias OctomoctoWeb.{NextGame, WhackLive}

  def show(conn, %{"id" => id}) do
    if state = Store.read(id) do
      render(conn, :show,
        page_title: "Whack (alpha)",
        id: id,
        settings_path: WhackLive.settings_path(state),
        user_token: user_token(conn.assigns.current_scope),
        # The end screen invites the player to try this game
        next_game: NextGame.pick("whack", id, state.needed > 1),
        noindex: true
      )
    else
      conn
      |> put_flash(:error, "This game does not exist (any more). Start a new one.")
      |> redirect(to: ~p"/whack")
    end
  end

  defp user_token(%{user: user}), do: OctomoctoWeb.UserSocket.user_token(user.id)
  defp user_token(nil), do: nil
end
