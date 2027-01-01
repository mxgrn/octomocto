defmodule Octomocto.Memory.DailyTest do
  use Octomocto.DataCase, async: true

  import Octomocto.AccountsFixtures

  alias Octomocto.DailyChallenge.Day
  alias Octomocto.Memory
  alias Octomocto.Memory.{Daily, Result, Themes}

  @date ~D[2027-10-10]

  # A result with the theme, some days before @date
  defp result(theme, attrs \\ %{}) do
    Repo.insert!(
      struct!(
        %Result{
          game_id: "game",
          settings: %{},
          theme: theme,
          score: 16,
          elapsed_ms: 1000,
          inserted_at: DateTime.new!(Date.add(@date, -3), ~T[12:00:00.000000])
        },
        attrs
      )
    )
  end

  @config %{"theme" => "sushi", "set" => 2, "cards" => 24, "bombs" => 0, "max_errors" => nil}
  @day %Day{date: @date, game: "memory", config: @config}

  # The theme was the theme of the day some days before @date
  defp theme_of_the_day(theme, days_before) do
    Repo.insert!(%Day{
      date: Date.add(@date, -days_before),
      game: "memory",
      config: %{"theme" => theme}
    })
  end

  describe "pick_theme/1" do
    # Each day is in the season of two themes, which are always in the
    # pool. They were the last themes before @date, so their turn is last.
    setup do
      theme_of_the_day("autumn", 1)
      theme_of_the_day("spring", 2)
      :ok
    end

    test "takes a theme that was never the theme of the day first" do
      result("sushi")
      result("ocean")
      theme_of_the_day("sushi", 3)

      assert Daily.pick_theme(@date) == "ocean"
    end

    test "takes the theme that was the theme of the day longest ago" do
      result("sushi")
      result("ocean")
      theme_of_the_day("ocean", 3)
      theme_of_the_day("sushi", 4)

      assert Daily.pick_theme(@date) == "sushi"
    end

    test "takes only the 10 themes with the most results" do
      themes = ~w(sushi food desert ocean monsters insects eighties animals flowers birds)

      for {theme, days_before} <- Enum.with_index(themes, 3) do
        result(theme)
        result(theme)
        theme_of_the_day(theme, days_before)
      end

      result("pets")

      refute Daily.pick_theme(@date) == "pets"
    end

    test "does not count the runs of the daily challenge" do
      result("sushi")
      result("ocean", %{settings: %{"daily" => "2027-10-07"}})

      assert Daily.pick_theme(@date) == "sushi"
    end

    test "does not count the results from more than 30 days before" do
      result("sushi")
      result("ocean", %{inserted_at: DateTime.new!(Date.add(@date, -31), ~T[23:00:00.000000])})

      assert Daily.pick_theme(@date) == "sushi"
    end

    test "does not take a theme that is out of its season" do
      result("sushi")
      result("christmas_26")

      assert Daily.pick_theme(@date) == "sushi"
    end

    test "takes a theme in its season, also with no results" do
      date = ~D[2027-02-05]
      Repo.insert!(%Day{date: ~D[2027-02-04], game: "memory", config: %{"theme" => "sushi"}})

      result("sushi", %{inserted_at: ~U[2027-02-01 12:00:00.000000Z]})

      assert Daily.pick_theme(date) == "valentines_day"
    end

    test "a season with no end gives no place to a theme with no results" do
      result("sushi")
      theme_of_the_day("sushi", 3)

      assert Daily.pick_theme(@date) == "sushi"
    end

    test "with no results, takes one of the themes of the day" do
      assert Daily.pick_theme(@date) in Enum.map(Themes.list(@date), & &1.name)
    end
  end

  describe "pick_board/2" do
    # The pick is random, so each test looks at many picks
    defp boards(theme, previous \\ nil),
      do: for(_ <- 1..300, do: Daily.pick_board(Themes.get(theme), previous))

    test "gives a field that a game can have" do
      for board <- boards("sushi") do
        assert board["cards"] in Memory.Board.sizes("sushi", board["set"])
        assert board["bombs"] in Memory.Board.bomb_counts(board["set"], board["cards"])
        assert board["max_errors"] in [nil, 2, 0]
      end
    end

    test "has all the locks" do
      assert boards("sushi") |> Enum.map(& &1["max_errors"]) |> Enum.uniq() |> Enum.sort() ==
               [0, 2, nil]
    end

    test "a field has at most 24 cards" do
      for board <- boards("sushi"), do: assert(board["cards"] <= 24)
    end

    test "a hard theme never has the lock with no errors" do
      refute Enum.any?(boards("cats"), &(&1["max_errors"] == 0))
    end

    test "a field with the lock with no errors never has bombs" do
      refute Enum.any?(boards("sushi"), &(&1["max_errors"] == 0 and &1["bombs"] > 0))
    end

    test "bombs are only on a field of 20 or more cards, in the places of one set" do
      for %{"bombs" => bombs} = board when bombs > 0 <- boards("sushi") do
        assert board["cards"] >= 20
        assert bombs == board["set"]
      end
    end

    test "is not the same as the field of the day before" do
      previous = %{"set" => 2, "cards" => 16, "bombs" => 0, "max_errors" => nil}

      refute Enum.any?(boards("sushi", previous), &(&1 == previous))
    end
  end

  test "result_settings/4 has the day, and the bombs only when the field has them" do
    assert Daily.result_settings(@date, 2, 24, 0) ==
             %{"set" => 2, "cards" => 24, "players" => 1, "daily" => "2027-10-10"}

    assert %{"bombs" => 2} = Daily.result_settings(@date, 2, 24, 2)
  end

  describe "best_results/1" do
    # A run of @day
    defp run(attrs) do
      result("sushi", Map.merge(%{settings: Daily.result_settings(@date, 2, 24, 0)}, attrs))
    end

    test "gives the best run of each user, the fastest first" do
      [ann, bob] = for _ <- 1..2, do: user_fixture()
      run(%{user_id: ann.id, elapsed_ms: 3000})
      run(%{user_id: ann.id, elapsed_ms: 2000})
      run(%{user_id: bob.id, elapsed_ms: 1000})

      assert [%{user_id: bob_id, elapsed_ms: 1000}, %{user_id: ann_id, elapsed_ms: 2000}] =
               Daily.best_results(@day)

      assert {bob_id, ann_id} == {bob.id, ann.id}
    end

    test "gives the best run of each guest, among the users" do
      guest_id = Ecto.UUID.generate()
      other_id = Ecto.UUID.generate()

      Octomocto.Guests.save(
        [%{guest_id: guest_id, name: "Zippy Sponge"}, %{guest_id: other_id, name: "Calm Crab"}],
        DateTime.utc_now()
      )

      run(%{guest_id: guest_id, elapsed_ms: 3000})
      run(%{guest_id: guest_id, elapsed_ms: 1500})
      run(%{guest_id: other_id, elapsed_ms: 2500})
      run(%{user_id: user_fixture().id, elapsed_ms: 2000})

      assert [
               %{elapsed_ms: 1500, guest: %{name: "Zippy Sponge"}},
               %{elapsed_ms: 2000, guest: nil},
               %{elapsed_ms: 2500, guest: %{name: "Calm Crab"}}
             ] = Daily.best_results(@day)
    end

    test "has no guests without an id, no usual results and no runs of another day" do
      user = user_fixture()
      run(%{user_id: nil})
      run(%{user_id: user.id, settings: %{"set" => 2, "cards" => 24, "players" => 1}})
      run(%{user_id: user.id, settings: Daily.result_settings(Date.add(@date, -1), 2, 24, 0)})

      assert Daily.best_results(@day) == []
    end
  end
end
