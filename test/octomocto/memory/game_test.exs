defmodule Octomocto.Memory.GameTest do
  use Octomocto.DataCase, async: true

  import Octomocto.GameHelpers
  import Octomocto.AccountsFixtures

  alias Octomocto.{Lobby, Memory}
  alias Octomocto.Friends.Follow
  alias Octomocto.Memory.Game

  test "lobby_entry/1 gives no bombs for a stored state from before the bombs" do
    player = %{name: "Zippy Sponge", color_name: "lime", left: nil, joined_at: 1, score: 0}

    state = %{
      id: "game",
      public: true,
      listed: true,
      ready: false,
      needed: 2,
      created_at: 1,
      campaign: nil,
      theme: "monsters",
      set: 2,
      size: 60,
      turn: "player",
      players: %{"player" => player}
    }

    assert %{settings: %{bombs: 0}} = Game.lobby_entry(state)
  end

  describe "players" do
    # One player and a private game, if the test has no `@tag players: n`
    # or `@tag public: true`
    setup tags do
      id = "game-#{System.unique_integer([:positive])}"

      config =
        [players: tags[:players] || 1, public: tags[:public] || false] ++ (tags[:config] || [])

      pid = start_supervised!(memory_game(id, config))
      Ecto.Adapters.SQL.Sandbox.allow(Repo, self(), pid)
      Phoenix.PubSub.subscribe(Octomocto.PubSub, Game.topic(id))
      %{id: id, pid: pid}
    end

    test "join/5 with the id of a player gives the same player back", %{id: id} do
      {:ok, player_id, _} = Memory.join(id)

      assert {:ok, ^player_id, %{players: [%{id: ^player_id}]}} =
               Memory.join(id, nil, nil, player_id)
    end

    @tag config: [rejoin_grace_ms: :timer.minutes(1)]
    test "a player can join again after its process stops", %{id: id, pid: pid} do
      task = Task.async(fn -> Memory.join(id) end)
      {:ok, player_id, _} = Task.await(task)
      ref = Process.monitor(task.pid)
      assert_receive {:DOWN, ^ref, :process, _, _}
      _ = :sys.get_state(pid)

      assert {:ok, ^player_id, %{players: [%{id: ^player_id}]}} =
               Memory.join(id, nil, nil, player_id)
    end

    @tag players: 2
    test "the players have different colors", %{id: id} do
      {:ok, _, _} = Memory.join(id)
      {:ok, _, %{players: [first, second]}} = Memory.join(id)

      assert first.color != second.color
    end

    @tag players: 2
    test "a player is removed after the process of the player stops", %{id: id} do
      {:ok, first, _} = Memory.join(id)
      assert_receive {:memory_state, %{players: [_]}}

      Task.async(fn -> Memory.join(id) end) |> Task.await()

      assert_receive {:memory_state, %{players: [_, _]}}
      assert_receive {:memory_state, %{players: [%{id: ^first}]}}
    end

    @tag players: 2
    test "a finished field makes friends of the creator and a player from a shared link",
         %{id: id, pid: pid} do
      [creator, friend] = for _ <- 1..2, do: user_fixture()
      {:ok, first, _} = Memory.join(id, creator.id)
      {:ok, _, _} = Memory.join(id, friend.id)

      # The first player turns all pairs, so the turn does not change
      %{cards: cards} = :sys.get_state(pid)

      for {_image, pair} <- cards |> Enum.with_index() |> Enum.group_by(&elem(&1, 0).image),
          {_card, i} <- pair,
          do: Memory.flip(id, first, i)

      assert {:ok, nil, %{finished: true}} = Memory.watch(id)

      assert Repo.all(
               from f in Follow, where: f.follower_id == ^creator.id, select: f.followed_id
             ) ==
               [friend.id]
    end

    test "the state counts the accepted flips of the field", %{id: id} do
      {:ok, player, %{flips: 0}} = Memory.join(id)

      # The card is already face up, so the second flip is ignored
      Memory.flip(id, player, 0)
      Memory.flip(id, player, 0)
      assert {:ok, nil, %{flips: 1}} = Memory.watch(id)

      Memory.restart(id, player)
      assert {:ok, nil, %{flips: 0}} = Memory.watch(id)
    end

    @tag config: [bombs: 2]
    test "the board has a key and the scrambled images, with 0 for a bomb", %{id: id, pid: pid} do
      {:ok, _, %{board: board}} = Memory.join(id)
      <<key::binary-size(16), scrambled::binary-size(16)>> = Base.decode64!(board)

      images = for card <- :sys.get_state(pid).cards, do: card.image || 0
      assert key |> :crypto.exor(scrambled) |> :binary.bin_to_list() == images
    end

    @tag players: 2
    test "there is no board before all players are in", %{id: id} do
      assert {:ok, _, %{waiting: true, board: nil}} = Memory.join(id)
    end

    test "a process that joins a full game only watches", %{id: id} do
      {:ok, _, _} = Memory.join(id)

      assert {:ok, nil, %{players: [_]}} = Memory.join(id)
    end

    @tag players: 2, config: [local: true]
    test "the first process that joins a local game holds all seats, with no names", %{id: id} do
      assert {:ok, first, %{waiting: false, players: [%{id: first, name: nil}, %{name: nil}]}} =
               Memory.join(id, nil, "Zippy Sponge")

      assert {:ok, nil, %{players: [_, _]}} = Memory.join(id)
    end

    @tag players: 2, config: [local: true]
    test "a flip in a local game is a flip of the player of the turn", %{id: id, pid: pid} do
      {:ok, first, %{players: [_, %{id: second}]}} = Memory.join(id)
      %{cards: [card | _] = cards} = :sys.get_state(pid)
      miss = Enum.find_index(cards, &(&1.image != card.image))

      # A miss gives the turn to the second player
      Memory.flip(id, first, 0)
      Memory.flip(id, first, miss)
      Memory.flip(id, first, 0)

      assert {:ok, nil, %{turn: ^second, ongoing: true}} = Memory.watch(id)
    end

    test "a finished field has the next game for the result screen", %{id: id, pid: pid} do
      {:ok, player, _} = Memory.join(id)
      clear_field(id, pid, player)

      assert {:ok, nil, %{finished: true, next_pick: %{game: game, new: true}}} = Memory.watch(id)
      assert game != "memory"
    end

    @tag players: 2, config: [local: true]
    test "a finished field of a local game counts a win", %{id: id, pid: pid} do
      {:ok, first, _} = Memory.join(id)
      clear_field(id, pid, first)

      assert {:ok, nil, %{finished: true, players: [%{wins: 1}, _]}} = Memory.watch(id)
    end

    @tag players: 2, config: [local: true]
    test "the results of a local game have a mark and no user", %{id: id, pid: pid} do
      {:ok, first, _} = Memory.join(id, user_fixture().id)
      clear_field(id, pid, first)
      _ = :sys.get_state(pid)

      settings = %{"set" => 2, "cards" => 16, "players" => 2, "local" => true}

      assert [%{settings: ^settings, user_id: nil}, %{settings: ^settings, user_id: nil}] =
               Repo.all(Memory.Result)
    end

    @tag players: 2, config: [local: true]
    test "all seats of a local game are removed after their process stops", %{id: id} do
      {:ok, _, %{players: [_, _]}} = Task.async(fn -> Memory.join(id) end) |> Task.await()

      assert_receive {:memory_state, %{players: []}}
    end

    @tag players: 2, config: [local: true, rejoin_grace_ms: :timer.minutes(1)]
    test "all seats of a local game come back with the first player", %{id: id, pid: pid} do
      first = join_and_stop(id, pid)
      assert {:ok, nil, %{players: [%{away: true}, %{away: true}]}} = Memory.watch(id)

      assert {:ok, ^first, %{players: [%{away: false}, %{away: false}]}} =
               Memory.join(id, nil, nil, first)
    end

    @tag players: 2, config: [local: true, rejoin_grace_ms: :timer.minutes(1)]
    test "the settings page holds all seats of a local game", %{id: id, pid: pid} do
      first = join_and_stop(id, pid)
      clear_field(id, pid, first)

      assert {:ok, %{players: [%{away: false}, %{away: false}]}} =
               Memory.edit_settings(id, first)
    end

    @tag players: 2, public: true
    test "a public game is open until it is full, then ongoing", %{id: id} do
      Lobby.subscribe(Game)
      {:ok, _, _} = Memory.join(id)
      assert_receive {:lobby_changed, Game, ^id, %{status: :open, seats_left: 1}}

      {:ok, _, _} = Memory.join(id)

      assert_receive {:lobby_changed, Game, ^id,
                      %{status: :ongoing, players: [%{turn: true}, %{turn: false}]}}
    end
  end

  describe "a game of the daily challenge" do
    setup tags do
      id = "game-#{System.unique_integer([:positive])}"
      daily = %{date: tags[:date] || Date.utc_today(), max_errors: tags[:max_errors]}
      pid = start_supervised!(memory_game(id, daily: daily))
      Ecto.Adapters.SQL.Sandbox.allow(Repo, self(), pid)
      {:ok, player, _} = Memory.join(id, user_fixture().id)
      %{id: id, pid: pid, player: player}
    end

    @tag max_errors: 2
    test "with 2 errors permitted, the run goes on after 2 errors", context do
      %{id: id, pid: pid, player: player} = context

      make_errors(id, pid, player, 2)

      assert {:ok, nil, %{finished: false, daily: %{errors: 2, max_errors: 2}}} = Memory.watch(id)
    end

    @tag max_errors: 2
    test "with 2 errors permitted, the run stops at the third error", context do
      %{id: id, pid: pid, player: player} = context

      make_errors(id, pid, player, 3)

      assert {:ok, nil, %{finished: true, failed: true}} = Memory.watch(id)
    end

    @tag max_errors: 0
    test "with no errors permitted, the run stops at the first error", context do
      %{id: id, pid: pid, player: player} = context

      make_errors(id, pid, player, 1)

      assert {:ok, nil, %{finished: true, failed: true}} = Memory.watch(id)
    end

    test "with no lock, an error does not stop the run", %{id: id, pid: pid, player: player} do
      make_errors(id, pid, player, 3)

      assert {:ok, nil, %{finished: false, daily: %{errors: 3, max_errors: nil}}} =
               Memory.watch(id)
    end

    test "a finished run is a result with the day in its settings", context do
      %{id: id, pid: pid, player: player} = context
      Octomocto.DailyChallenge.subscribe()
      today = Date.utc_today()

      clear_field(id, pid, player)

      assert_receive {:daily_result, ^today}
      settings = Memory.Daily.result_settings(today, 2, 16, 0)
      assert [%{settings: ^settings}] = Repo.all(Memory.Result)
    end

    @tag max_errors: 0
    test "a stopped run is not saved", %{id: id, pid: pid, player: player} do
      make_errors(id, pid, player, 1)
      _ = :sys.get_state(pid)

      assert Repo.all(Memory.Result) == []
    end

    @tag date: ~D[2026-01-01]
    test "a run that starts after its day is not saved", context do
      %{id: id, pid: pid, player: player} = context

      clear_field(id, pid, player)
      _ = :sys.get_state(pid)

      assert Repo.all(Memory.Result) == []
    end

    test "the row in the lists has the mark of the challenge", %{pid: pid} do
      assert %{daily: true} = Game.lobby_settings(:sys.get_state(pid))
    end

    @tag date: ~D[2026-01-01]
    test "restart/2 does nothing after the day of the game", context do
      %{id: id, pid: pid, player: player} = context
      Memory.flip(id, player, 0)

      Memory.restart(id, player)

      assert %{flips: 1} = :sys.get_state(pid)
    end
  end

  # The player makes errors that the game counts: a new card, and then a
  # card with another image that was seen
  defp make_errors(id, pid, player_id, count) do
    [[{_, seen} | _], [{_, other} | _] | others] =
      :sys.get_state(pid).cards
      |> Enum.with_index()
      |> Enum.group_by(&elem(&1, 0).image)
      |> Map.values()

    # A miss with two new cards is not an error
    Memory.flip(id, player_id, seen)
    Memory.flip(id, player_id, other)

    for [{_, new} | _] <- Enum.take(others, count) do
      Memory.flip(id, player_id, new)
      Memory.flip(id, player_id, seen)
    end
  end

  # The player turns all pairs, so the turn does not change
  defp clear_field(id, pid, player_id) do
    %{cards: cards} = :sys.get_state(pid)

    for {_image, pair} <- cards |> Enum.with_index() |> Enum.group_by(&elem(&1, 0).image),
        {_card, i} <- pair,
        do: Memory.flip(id, player_id, i)
  end

  # A process joins the game and stops. Gives the id of its player.
  defp join_and_stop(id, pid) do
    task = Task.async(fn -> Memory.join(id) end)
    {:ok, player_id, _} = Task.await(task)
    ref = Process.monitor(task.pid)
    assert_receive {:DOWN, ^ref, :process, _, _}
    _ = :sys.get_state(pid)
    player_id
  end
end
