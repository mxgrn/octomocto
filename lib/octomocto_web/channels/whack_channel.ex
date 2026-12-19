defmodule OctomoctoWeb.WhackChannel do
  @moduledoc """
  Connects one browser to a Whack game (see `OctomoctoWeb.GameChannel` for
  the join and the rejoin). Each change of the game is pushed as a
  `"state"` event. The browser of a player sends its taps as `"whack"`
  events with the `"hole"` and the time of the tap (`"at"`).
  """
  use Phoenix.Channel

  alias Octomocto.Whack
  alias OctomoctoWeb.{GameChannel, NextGame}

  @game [context: Whack, game: Whack.Game, salt: "whack player", kind: "whack"]

  @doc "The player id in the token of a player of the game, or nil."
  def player_id(game_id, token), do: GameChannel.verify_token(game_id, token, @game)

  @impl true
  def join("whack:" <> game_id, params, socket) do
    GameChannel.join(game_id, params, socket, @game)
  end

  @impl true
  def handle_in("whack", %{"hole" => hole} = params, socket) when is_integer(hole) do
    if socket.assigns.player_id,
      do: Whack.whack(socket.assigns.game_id, socket.assigns.player_id, hole, params["at"])

    {:noreply, socket}
  end

  def handle_in("restart", _params, socket) do
    Whack.restart(socket.assigns.game_id, socket.assigns.player_id)
    {:noreply, socket}
  end

  def handle_in("next_game", _params, socket) do
    NextGame.start(socket, @game)
    {:noreply, socket}
  end

  @impl true
  def handle_info({:whack_state, state}, socket) do
    push(socket, "state", state)
    {:noreply, socket}
  end

  def handle_info(message, socket), do: GameChannel.handle_info(message, socket, @game)
end
