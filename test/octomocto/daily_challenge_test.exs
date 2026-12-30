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

  describe "the past challenges" do
    @config %{"theme" => "sushi", "set" => 2, "cards" => 16, "bombs" => 0, "max_errors" => nil}

    # The challenge of the day that is `days` days ago
    defp past_day(days) do
      date = Date.add(Date.utc_today(), -days)
      Repo.insert!(%Day{date: date, game: "memory", config: @config})
    end

    defp past_run(day, attrs) do
      Repo.insert!(
        struct!(
          %Result{
            game_id: "game",
            settings: Daily.result_settings(day.date, 2, 16, 0),
            score: 16
          },
          attrs
        )
      )
    end

    test "history/3 gives the days before today, the newest first" do
      [_today, yesterday, older] = for days <- 0..2, do: past_day(days)

      assert nil |> DailyChallenge.history(nil) |> Enum.map(& &1.day) == [yesterday, older]
    end

    test "history/3 gives the days before a date" do
      [yesterday, older] = for days <- 1..2, do: past_day(days)

      assert [%{day: ^older}] = DailyChallenge.history(nil, nil, before: yesterday.date)
    end

    test "history/3 gives the winner and the best run of the user for each day" do
      [yesterday, older] = for days <- 1..2, do: past_day(days)
      [user, other] = for _ <- 1..2, do: user_fixture()
      past_run(yesterday, user_id: other.id, elapsed_ms: 1000)
      # A second run of the winner does not move the user down
      past_run(yesterday, user_id: other.id, elapsed_ms: 1500)
      past_run(yesterday, user_id: user.id, elapsed_ms: 3000)
      past_run(yesterday, user_id: user.id, elapsed_ms: 2000)
      past_run(older, user_id: user.id, elapsed_ms: 4000)

      assert [first, second] = DailyChallenge.history(Scope.for_user(user), nil)

      assert %{position: 1, mine?: false, result: %{elapsed_ms: 1000}} = first.winner
      assert first.winner.result.user.id == other.id
      assert %{position: 2, mine?: true, result: %{elapsed_ms: 2000}} = first.mine
      assert %{position: 1, mine?: true} = second.winner
      assert second.mine == second.winner
    end

    test "history/3 gives the best run of a guest" do
      day = past_day(1)
      guest_id = Ecto.UUID.generate()
      Octomocto.Guests.save([%{guest_id: guest_id, name: "Zippy Sponge"}], DateTime.utc_now())
      past_run(day, user_id: user_fixture().id, elapsed_ms: 1000)
      past_run(day, guest_id: guest_id, elapsed_ms: 2000)

      assert [%{mine: %{position: 2, result: %{guest: %{name: "Zippy Sponge"}}}}] =
               DailyChallenge.history(nil, guest_id)
    end

    test "history/3 gives the number of the players of each day" do
      [yesterday, older] = for days <- 1..2, do: past_day(days)
      user = user_fixture()
      guest_id = Ecto.UUID.generate()
      Octomocto.Guests.save([%{guest_id: guest_id, name: "Zippy Sponge"}], DateTime.utc_now())
      # Two runs of one player count one time
      for ms <- [1000, 2000], do: past_run(yesterday, user_id: user.id, elapsed_ms: ms)
      past_run(yesterday, user_id: user_fixture().id, elapsed_ms: 3000)
      past_run(yesterday, guest_id: guest_id, elapsed_ms: 4000)
      past_run(older, user_id: user.id, elapsed_ms: 1000)

      assert nil |> DailyChallenge.history(nil) |> Enum.map(& &1.total) == [3, 1]
    end

    test "history/3 gives no winner for a day with no results" do
      past_day(1)
      assert [%{winner: nil, mine: nil, total: 0}] = DailyChallenge.history(nil, nil)
    end

    test "get_past/1 gives only a stored day before today, and makes no day" do
      [today, yesterday] = for days <- 0..1, do: past_day(days)

      assert DailyChallenge.get_past(yesterday.date) == yesterday
      assert DailyChallenge.get_past(today.date) == nil
      assert DailyChallenge.get_past(~D[2020-01-01]) == nil
      assert Repo.aggregate(Day, :count) == 2
    end

    test "neighbors/1 gives the nearest past days" do
      [_today, yesterday, middle, oldest] = for days <- [0, 1, 3, 4], do: past_day(days)

      assert DailyChallenge.neighbors(middle) == {oldest.date, yesterday.date}
      assert DailyChallenge.neighbors(yesterday) == {middle.date, nil}
      assert DailyChallenge.neighbors(oldest) == {nil, middle.date}
    end

    test "results/3 gives all players of the day" do
      day = past_day(1)
      for ms <- 1..6, do: past_run(day, user_id: user_fixture().id, elapsed_ms: ms * 1000)

      assert day |> DailyChallenge.results(nil, nil) |> Enum.map(& &1.position) ==
               Enum.to_list(1..6)
    end
  end

  test "ends_at/1 is the start of the next day in UTC" do
    assert DailyChallenge.ends_at(%Day{date: @date}) == ~U[2027-07-11 00:00:00Z]
  end
end
