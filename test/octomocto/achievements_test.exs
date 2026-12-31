defmodule Octomocto.AchievementsTest do
  use Octomocto.DataCase, async: true

  import Octomocto.AccountsFixtures
  import Octomocto.ResultsFixtures

  alias Octomocto.{Achievements, NimbleMosaic, Notifications, Overlap}

  @day1 ~U[2027-01-01 10:00:00.000000Z]
  @day2 ~U[2027-01-02 10:00:00.000000Z]

  test "Grand Tour needs all games of the front page" do
    front_page = OctomoctoWeb.HomeLive.games() |> Enum.map(& &1.id) |> Enum.sort()

    assert all_games() == front_page
    assert Achievements.get("grand-tour").games == length(front_page)
  end

  describe "award/1" do
    test "gives the achievement when the user finishes the last necessary game" do
      user = user_fixture()
      finish_games([user_id: user.id], ["memory", "trains"])

      NimbleMosaic.save_results("a", %{}, 1000, [%{user_id: user.id, score: 5}])

      assert Map.keys(Achievements.earned(user.id)) == ["testing-the-waters"]

      assert [%{kind: :achievement, achievement: "testing-the-waters"}] =
               Notifications.list(user.id)
    end

    test "counts each game one time" do
      user = user_fixture()
      finish_games([user_id: user.id], ["memory", "memory"])

      NimbleMosaic.save_results("a", %{}, 1000, [%{user_id: user.id, score: 5}])

      assert Achievements.earned(user.id) == %{}
    end

    test "gives an achievement only one time" do
      user = user_fixture()
      finish_games([user_id: user.id], ["memory", "trains"])

      for id <- ["a", "b"],
          do: Overlap.save_results(id, %{}, 1000, [%{user_id: user.id, score: 5}])

      assert length(Notifications.list(user.id)) == 1
    end
  end

  describe "award_user/2" do
    test "gives all achievements with the times when the user reached them" do
      user = user_fixture()
      {first, rest} = Enum.split(all_games(), 3)
      finish_games([user_id: user.id], first, @day1)
      finish_games([user_id: user.id], rest, @day2)

      Achievements.award_user(user.id)

      assert Achievements.earned(user.id) == %{
               "testing-the-waters" => @day1,
               "grand-tour" => @day2
             }
    end

    test "with notify: false makes no notification" do
      user = user_fixture()
      finish_games([user_id: user.id], ["memory", "trains", "echo"])

      Achievements.award_user(user.id, notify: false)

      assert Map.keys(Achievements.earned(user.id)) == ["testing-the-waters"]
      assert Notifications.list(user.id) == []
    end
  end

  describe "progress/2" do
    test "gives the finished games and the missing games" do
      user = user_fixture()
      finish_games([user_id: user.id], all_games() -- ["echo", "set"])

      assert %{achievements: [waters, tour], missing: ["echo", "set"]} =
               Achievements.progress(:user_id, user.id)

      # The waters have more finished games than they need
      assert {waters.done, waters.games} == {3, 3}
      assert {tour.done, tour.games} == {10, 12}
    end

    test "a guest has the time of an achievement without a row" do
      guest_id = Ecto.UUID.generate()
      finish_games([guest_id: guest_id], ["memory", "trains", "echo"], @day1)

      %{achievements: achievements} = Achievements.progress(:guest_id, guest_id)

      assert Enum.map(achievements, & &1.earned_at) == [@day1, nil]
    end
  end

  describe "claims/1" do
    test "gives the achievements that a guest reached, the last one first" do
      guest_id = Ecto.UUID.generate()
      finish_games([guest_id: guest_id], all_games(), @day1)

      assert Enum.map(Achievements.claims(guest_id), & &1.id) == [
               "grand-tour",
               "testing-the-waters"
             ]
    end

    test "gives none for a guest with too few games, and with no id" do
      guest_id = Ecto.UUID.generate()
      finish_games([guest_id: guest_id], ["memory", "trains"])

      assert Achievements.claims(guest_id) == []
      assert Achievements.claims(nil) == []
    end
  end
end
