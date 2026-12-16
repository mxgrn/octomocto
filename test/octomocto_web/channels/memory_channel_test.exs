defmodule OctomoctoWeb.MemoryChannelTest do
  # Not async: the game process reads the public id of the user (see
  # `Octomocto.Seats.add/7`), so it needs the shared sandbox
  use OctomoctoWeb.ChannelCase, async: false

  import Octomocto.GameHelpers

  setup do
    id = "game-#{System.unique_integer([:positive])}"
    start_supervised!(memory_game(id))
    %{id: id}
  end

  test "a player gets the board in the join reply and in each state", %{id: id} do
    {:ok, %{state: %{board: board}}, socket} = join_memory(id)
    assert is_binary(board)

    push(socket, "flip", %{"card" => 0})

    assert_push "state", %{flips: 1, board: board}
    assert is_binary(board)
  end

  test "a watcher never gets the board", %{id: id} do
    {:ok, player, _} = Octomocto.Memory.join(id)
    {:ok, %{player_id: nil, state: state}, _socket} = join_memory(id)
    refute is_map_key(state, :board)

    Octomocto.Memory.flip(id, player, 0)

    assert_push "state", %{flips: 1} = state
    refute is_map_key(state, :board)
  end

  defp join_memory(id) do
    OctomoctoWeb.UserSocket
    |> socket()
    |> subscribe_and_join(OctomoctoWeb.MemoryChannel, "memory:" <> id)
  end
end
