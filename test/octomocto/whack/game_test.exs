defmodule Octomocto.Whack.GameTest do
  use ExUnit.Case, async: true

  alias Octomocto.Seats
  alias Octomocto.Whack.Game

  # A running solo game with one squid of the player in hole 0
  defp state(now, mole) do
    %{
      started_at: now - 10_000,
      finished_at: nil,
      players: %{"p1" => %{score: 0, hits: 0, misses: 0, bombs: 0, gifts: 0}},
      moles: [
        Map.merge(
          %{id: 1, hole: 0, kind: :mole, owner: "p1", hit_by: nil, hit_at: nil, points: nil},
          mole
        )
      ],
      next_mole_id: 2,
      next_bomb_at: now + 60_000
    }
  end

  defp whack(state, at) do
    {:publish, :ok, state} = Game.handle_move({:whack, "p1", 0, at}, state)
    state.players["p1"]
  end

  test "a tap that comes to the server late hits the squid that was up at the tap" do
    now = System.system_time(:millisecond)
    until = now - 400
    state = state(now, %{from: until - 900, until: until})

    assert %{hits: 1, misses: 0, score: 1} = whack(state, until + 100)
  end

  test "a tap that comes to the server late gets the points of the tap time" do
    now = System.system_time(:millisecond)
    from = now - 700
    state = state(now, %{from: from, until: from + 900})

    # 100 ms after the pop-up animation: in the first third
    assert %{hits: 1, score: 3} = whack(state, from + 220)
  end

  test "a tap before the squid came up is a miss" do
    now = System.system_time(:millisecond)
    state = state(now, %{from: now - 100, until: now + 800})

    assert %{hits: 0, misses: 1, score: -1} = whack(state, now - 200)
  end

  # A field whose time is over: the next tick finishes it
  defp finish(players) do
    now = System.system_time(:millisecond)
    state = %{field_id: "f1", started_at: now - 60_000, finished_at: nil, players: players}
    state = Map.merge(state, %{moles: [], final_players: nil})

    {:publish, state} = Game.handle_message({:whack_tick, "f1"}, state)
    state
  end

  defp seat(name, joined_at, score) do
    %{name: name, color: "#fff", color_name: "pink", joined_at: joined_at, left: nil}
    |> Map.merge(%{score: score, hits: score, misses: 0, bombs: 0, gifts: 0})
  end

  test "the final result stays when the players leave" do
    state = finish(%{"p1" => seat("Ann", 1, 5), "p2" => seat("Bob", 2, 7)})
    state = state |> Seats.remove("p1") |> Seats.remove("p2")

    assert %{
             final_players: [
               %{id: "p1", name: "Ann", color_name: "pink", score: 5},
               %{id: "p2", name: "Bob", color_name: "pink", score: 7}
             ],
             counts: [%{id: "p1", hits: 5}, %{id: "p2", hits: 7}]
           } = Game.public_field(state)
  end

  test "a new field has no final result" do
    state = finish(%{"p1" => seat("Ann", 1, 5)})

    assert %{final_players: nil} = state |> Game.new_field() |> Game.public_field()
  end
end
