defmodule Octomocto.DailyChallengeTest do
  use Octomocto.DataCase, async: true

  import Octomocto.AccountsFixtures

  alias Octomocto.Accounts.Scope
  alias Octomocto.DailyChallenge
  alias Octomocto.DailyChallenge.Day
  alias Octomocto.Memory.{Daily, Result}

  @date ~D[2027-07-10]

  describe "get/1" do
    test "makes the challenge of the day one time" do
      assert %Day{date: @date, game: "memory", config: %{"theme" => _} = config} =
               DailyChallenge.get(@date)

      assert %Day{config: ^config} = DailyChallenge.get(@date)
      assert Repo.aggregate(Day, :count) == 1
    end

    test "the field is not the same as the field of the day before" do
      board = %{"set" => 2, "cards" => 16, "bombs" => 0, "max_errors" => nil}

      Repo.insert!(%Day{
        date: Date.add(@date, -1),
        game: "memory",
        config: Map.put(board, "theme", "sushi")
      })

      for _ <- 1..50 do
        Repo.delete_all(from d in Day, where: d.date == ^@date)
        refute Map.delete(DailyChallenge.get(@date).config, "theme") == board
      end
    end
  end

  describe "standings/3" do
    setup do
      config = %{"theme" => "sushi", "set" => 2, "cards" => 16, "bombs" => 0, "max_errors" => nil}
      %{day: %Day{date: @date, game: "memory", config: config}}
    end

    # A run of the day by a new user
    defp run(elapsed_ms) do
      user = user_fixture()

      Repo.insert!(%Result{
        game_id: "game",
        settings: Daily.result_settings(@date, 2, 16, 0),
        score: 16,
        elapsed_ms: elapsed_ms,
        user_id: user.id
      })

      user
    end

    test "gives the 5 best results with their positions", %{day: day} do
      for ms <- [6000, 5000, 4000, 3000, 2000, 1000], do: run(ms)

      assert %{top: top, mine: nil} = DailyChallenge.standings(day, nil, nil)

      assert Enum.map(top, &{&1.position, &1.result.elapsed_ms}) ==
               [{1, 1000}, {2, 2000}, {3, 3000}, {4, 4000}, {5, 5000}]
    end

    test "gives the result of a user who is below the top", %{day: day} do
      [last | _] = for ms <- [6000, 5000, 4000, 3000, 2000, 1000], do: run(ms)

      assert %{mine: %{position: 6, result: %{elapsed_ms: 6000}}} =
               DailyChallenge.standings(day, Scope.for_user(last), nil)
    end

    test "a user in the top has no other line", %{day: day} do
      user = run(1000)

      assert %{top: [_], mine: nil} = DailyChallenge.standings(day, Scope.for_user(user), nil)
    end

    test "gives the result of a guest who is below the top", %{day: day} do
      for ms <- [5000, 4000, 3000, 2000, 1000], do: run(ms)
      guest_id = Ecto.UUID.generate()
      Octomocto.Guests.save([%{guest_id: guest_id, name: "Zippy Sponge"}], DateTime.utc_now())

      Repo.insert!(%Result{
        game_id: "game",
        settings: Daily.result_settings(@date, 2, 16, 0),
        score: 16,
        elapsed_ms: 6000,
        guest_id: guest_id
      })

      assert %{mine: %{position: 6, result: %{guest_id: ^guest_id}}} =
               DailyChallenge.standings(day, nil, guest_id)
    end
  end

  test "ends_at/1 is the start of the next day in UTC" do
    assert DailyChallenge.ends_at(%Day{date: @date}) == ~U[2027-07-11 00:00:00Z]
  end
end
