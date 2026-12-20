defmodule OctomoctoWeb.GameChannelTest do
  # The Nimble Mosaic channel uses OctomoctoWeb.GameChannel for the join and the
  # rejoin
  # Not async: the game process reads the public id of the user (see
  # `Octomocto.Seats.add/7`), so it needs the shared sandbox
  use OctomoctoWeb.ChannelCase, async: false

  import Octomocto.GameHelpers
  import Octomocto.AccountsFixtures

  alias Octomocto.{OnlineUsers, Visitors}
  alias OctomoctoWeb.{NimbleMosaicChannel, UserSocket}

  setup do
    id = "game-#{System.unique_integer([:positive])}"
    pid = start_supervised!(nimble_mosaic_game(id, players: 2))
    %{id: id, pid: pid}
  end

  defp join_game(id, params \\ %{}) do
    UserSocket
    |> socket()
    |> subscribe_and_join(NimbleMosaicChannel, "nimble-mosaic:" <> id, params)
  end

  test "a join with the token of a player gives the same player", %{id: id} do
    {:ok, %{player_id: player_id, token: token}, _socket} = join_game(id)

    assert {:ok, %{player_id: ^player_id}, _socket} = join_game(id, %{"token" => token})
  end

  test "a join from a list of open games marks the seat, and a rejoin keeps the mark",
       %{id: id, pid: pid} do
    {:ok, %{player_id: lobby_id, token: token}, _socket} = join_game(id, %{"from" => "lobby"})
    {:ok, %{player_id: direct_id}, _socket} = join_game(id)

    {:ok, %{player_id: ^lobby_id}, _socket} = join_game(id, %{"token" => token})

    {_game, state} = :sys.get_state(pid)

    assert %{^lobby_id => %{from_lobby: true}, ^direct_id => %{from_lobby: false}} =
             state.players
  end

  test "a signed-in player is online as playing the game", %{id: id} do
    user = user_fixture()

    {:ok, _reply, _socket} =
      UserSocket
      |> socket(nil, %{user_id: user.id})
      |> subscribe_and_join(NimbleMosaicChannel, "nimble-mosaic:" <> id, %{})

    assert OnlineUsers.activities([user.id]) == %{
             user.id => %{kind: "nimble-mosaic", doing: "playing"}
           }
  end

  test "a guest in a game is a visitor", %{id: id} do
    guest_id = Ecto.UUID.generate()

    {:ok, _reply, _socket} =
      UserSocket
      |> socket(nil, %{user_id: nil, guest_id: guest_id})
      |> subscribe_and_join(NimbleMosaicChannel, "nimble-mosaic:" <> id, %{})

    assert Visitors.online?(Visitors.key(nil, guest_id))
  end

  test "a join with a bad token gives a new player", %{id: id} do
    {:ok, %{player_id: player_id}, _socket} = join_game(id)

    assert {:ok, %{player_id: other_id}, _socket} = join_game(id, %{"token" => "bad"})
    assert other_id != player_id
  end

  test "a join with watch: true only watches, also when the game has a free seat", %{id: id} do
    assert {:ok, %{player_id: nil, token: nil, state: %{players: []}}, _socket} =
             join_game(id, %{"watch" => true})
  end

  test "a join of a full game only watches", %{id: id} do
    {:ok, _reply, _socket} = join_game(id)
    {:ok, _reply, _socket} = join_game(id)

    assert {:ok, %{player_id: nil, token: nil}, _socket} = join_game(id)
  end

  test "a watcher is counted, and the channels get the new count", %{id: id} do
    {:ok, %{watchers: 0}, _socket} = join_game(id)

    assert {:ok, %{watchers: 1}, _socket} = join_game(id, %{"watch" => true})
    assert_push "watchers", %{count: 1}
  end

  test "next_game sends all players, but not the watchers, to the same next game", %{id: id} do
    {:ok, _reply, socket} = join_game(id)
    {:ok, _reply, _socket} = join_game(id)
    {:ok, _reply, _socket} = join_game(id, %{"watch" => true})

    push(socket, "next_game", %{})

    assert_push "next_game", %{id: next_id}
    assert_push "next_game", %{id: ^next_id}
    refute_push "next_game", _
  end

  test "next_game starts the game that the finished game picked", %{id: id, pid: pid} do
    {:ok, _reply, socket} = join_game(id)
    pick = %{game: "sudoku", new: false}

    # As after the end of a field: the game has the pick, also in its store
    {_game, state} =
      :sys.replace_state(pid, fn {game, state} -> {game, Map.put(state, :next_pick, pick)} end)

    Octomocto.NimbleMosaic.Store.write(state)

    push(socket, "next_game", %{})

    assert_push "next_game", %{id: next_id}
    assert Octomocto.Sudoku.Store.read(next_id)
  end

  test "the channel joins again when the game process stops", %{id: id, pid: pid} do
    {:ok, _reply, _socket} = join_game(id)

    # As when the node of the game stops
    Process.exit(pid, :kill)

    assert_push "joined", %{state: %{players_needed: 2}}
  end
end
