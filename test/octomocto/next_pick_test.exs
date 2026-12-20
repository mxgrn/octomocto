defmodule Octomocto.NextPickTest do
  use Octomocto.DataCase, async: true

  import Octomocto.AccountsFixtures

  alias Octomocto.NextPick

  @games ~w(afterglow echo graze mahjong memory nimble-mosaic overlap schulte set sudoku trains whack)

  # The history of a player who played the games, none of them in the last days
  defp played(games), do: Map.new(games, &{&1, 0})

  describe "choose/3" do
    test "gives a single player a game that is new for the player" do
      history = played(@games -- ["echo"])

      assert NextPick.choose("memory", "seed", [history]) == %{game: "echo", new: true}
    end

    test "gives a single player who played all games the game that the player played most in the last days" do
      history = Map.merge(played(@games), %{"sudoku" => 3, "echo" => 1})

      assert NextPick.choose("memory", "seed", [history]) == %{game: "sudoku", new: false}
    end

    test "gives the players of a game the game that is new for the most players" do
      histories = [played(@games -- ["echo", "set"]), played(@games -- ["echo"])]

      assert NextPick.choose("memory", "seed", histories) == %{game: "echo", new: false}
    end

    test "gives players who played all games the game that they played most in the last days" do
      histories = [
        Map.merge(played(@games), %{"sudoku" => 2, "trains" => 3}),
        Map.merge(played(@games), %{"sudoku" => 2})
      ]

      assert NextPick.choose("memory", "seed", histories) == %{game: "sudoku", new: false}
    end

    test "never gives 3 players Whack-a-Squid, which has a board for 2" do
      for seed <- 1..50 do
        assert NextPick.choose("memory", seed, [%{}, %{}, %{}]).game != "whack"
      end
    end

    test "never gives the game that the players are in" do
      for seed <- 1..50 do
        assert NextPick.choose("memory", seed, [%{}]).game != "memory"
      end
    end
  end

  describe "histories/1" do
    test "gives the games of each player, with the number of results in the last 30 days" do
      user = user_fixture()
      guest_id = Ecto.UUID.generate()
      Octomocto.Guests.save([%{guest_id: guest_id, name: "Zippy Sponge"}], DateTime.utc_now())

      Repo.insert!(%Octomocto.Echo.Result{
        game_id: "a",
        settings: %{},
        score: 1,
        user_id: user.id
      })

      Repo.insert!(%Octomocto.Sudoku.Result{
        game_id: "b",
        settings: %{},
        score: 1,
        elapsed_ms: 1,
        user_id: user.id,
        inserted_at: DateTime.add(DateTime.utc_now(), -31, :day)
      })

      Repo.insert!(%Octomocto.Trains.Result{
        game_id: "c",
        settings: %{},
        score: 1,
        guest_id: guest_id
      })

      players = [%{user_id: user.id, guest_id: nil}, %{user_id: nil, guest_id: guest_id}]

      assert NextPick.histories(players) == [%{"echo" => 1, "sudoku" => 0}, %{"trains" => 1}]
    end
  end
end
