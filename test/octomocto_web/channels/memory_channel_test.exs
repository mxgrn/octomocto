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

  describe "the restart of a game of the daily challenge" do
    defp daily_game(date) do
      id = "game-#{System.unique_integer([:positive])}"
      start_supervised!(memory_game(id, daily: %{date: date, max_errors: nil}), id: id)
      id
    end

    test "on the day of the game, starts a new field in the same game" do
      {:ok, _, socket} = join_memory(daily_game(Date.utc_today()))
      push(socket, "flip", %{"card" => 0})
      assert_push "state", %{flips: 1}

      ref = push(socket, "restart", %{})

      assert_reply ref, :ok, reply
      assert reply == %{}
      assert_push "state", %{flips: 0}
    end

    test "after the day of the game, gives the id of a game of the new day" do
      {:ok, _, socket} = join_memory(daily_game(~D[2026-01-01]))

      ref = push(socket, "restart", %{})

      assert_reply ref, :ok, %{id: id}
      today = Date.utc_today()
      assert %{daily: %{date: ^today}} = Octomocto.Memory.Store.read(id)
    end

    test "after the day of the game, a watcher starts no game" do
      id = daily_game(~D[2026-01-01])
      {:ok, _, _} = Octomocto.Memory.join(id)
      {:ok, %{player_id: nil}, socket} = join_memory(id)

      ref = push(socket, "restart", %{})

      assert_reply ref, :ok, reply
      assert reply == %{}
    end
  end

  defp join_memory(id) do
    OctomoctoWeb.UserSocket
    |> socket()
    |> subscribe_and_join(OctomoctoWeb.MemoryChannel, "memory:" <> id)
  end
end
