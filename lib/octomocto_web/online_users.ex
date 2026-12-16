defmodule OctomoctoWeb.OnlineUsers do
  @moduledoc """
  The `on_mount` hook that tracks a signed-in user on each LiveView page
  (see `Octomocto.OnlineUsers`). The settings page of a game has the id of
  the game as its kind.
  """
  alias OctomoctoWeb.{
    AfterglowLive,
    EchoLive,
    GrazeLive,
    MahjongLive,
    MemoryLive,
    OverlapLive,
    NimbleMosaicLive,
    SchulteLive,
    SetGameLive,
    SudokuLive,
    TrainsLive,
    WhackLive
  }

  @kinds %{
    AfterglowLive => "afterglow",
    EchoLive => "echo",
    GrazeLive => "graze",
    MahjongLive => "mahjong",
    MemoryLive => "memory",
    OverlapLive => "overlap",
    NimbleMosaicLive => "nimble-mosaic",
    SchulteLive => "schulte",
    SetGameLive => "set",
    SudokuLive => "sudoku",
    TrainsLive => "trains",
    WhackLive => "whack"
  }

  def on_mount(:default, _params, _session, socket) do
    with true <- Phoenix.LiveView.connected?(socket),
         %{user: %{id: user_id}} <- socket.assigns[:current_scope] do
      kind = @kinds[socket.view]
      doing = if kind, do: "settings"
      Octomocto.OnlineUsers.track(self(), user_id, %{kind: kind, doing: doing})
    end

    {:cont, socket}
  end
end
