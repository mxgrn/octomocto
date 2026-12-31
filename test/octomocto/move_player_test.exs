defmodule Octomocto.MovePlayerTest do
  use Octomocto.DataCase, async: true

  import Ecto.Query
  import Octomocto.AccountsFixtures
  import Octomocto.ResultsFixtures

  alias Octomocto.Accounts.Scope
  alias Octomocto.Guests.Guest
  alias Octomocto.{Achievements, Banners, Friends, GameSettings, Memory, MovePlayer, NimbleMosaic}
  alias Octomocto.{Notifications, Overlap, Ratings, Stats, Trains}

  defp guest_with_results do
    id = Ecto.UUID.generate()
    guest = %{user_id: nil, guest_id: id, name: "Brave Otter", score: 5}

    NimbleMosaic.save_results("a", %{}, 1000, [guest])
    Overlap.save_results("b", %{}, 1000, [guest])
    id
  end

  describe "guest_to_user/2" do
    test "moves the results of all games and deletes the guest" do
      guest_id = guest_with_results()
      other_id = guest_with_results()
      user = user_fixture()

      MovePlayer.guest_to_user(guest_id, user.id)

      assert Stats.games_of(:user_id, user.id) == %{"nimble-mosaic" => 1, "overlap" => 1}
      assert Repo.all(Guest) |> Enum.map(& &1.id) == [other_id]
      assert Stats.games_of(:guest_id, other_id) == %{"nimble-mosaic" => 1, "overlap" => 1}
    end

    test "moves the settings, but the settings of the user stay" do
      guest_id = Ecto.UUID.generate()
      scope = Scope.for_user(user_fixture())
      GameSettings.put(nil, guest_id, "memory", %{"cards" => "16"})
      GameSettings.put(nil, guest_id, "trains", %{"pace" => "easy"})
      GameSettings.put(scope, nil, "trains", %{"pace" => "expert"})

      MovePlayer.guest_to_user(guest_id, scope.user.id)

      assert GameSettings.get(scope, nil, "memory") == %{"cards" => "16"}
      assert GameSettings.get(scope, nil, "trains") == %{"pace" => "expert"}
      assert GameSettings.get(nil, guest_id, "trains") == nil
    end

    test "moves the closed banners, also when the user closed one of them" do
      guest_id = Ecto.UUID.generate()
      scope = Scope.for_user(user_fixture())
      expires_at = DateTime.add(DateTime.utc_now(), 1, :day)

      for closers <- [[nil], [nil, scope]] do
        {:ok, banner} = Banners.create_banner(%{text: "Hello", expires_at: expires_at})
        for closer <- closers, do: Banners.record_close(banner.id, closer, {guest_id, "Otter"})
      end

      MovePlayer.guest_to_user(guest_id, scope.user.id)

      assert Banners.active_banners(nil, scope) == []
    end

    test "gives the user the achievements of the guest, without a notification" do
      guest_id = Ecto.UUID.generate()
      finish_games([guest_id: guest_id], ["memory", "trains", "echo"])
      user = user_fixture()

      MovePlayer.guest_to_user(guest_id, user.id)

      assert Map.keys(Achievements.earned(user.id)) == ["testing-the-waters"]
      assert Notifications.list(user.id) == []
    end
  end

  describe "user_to_user/2" do
    setup do
      %{from: user_fixture(), to: user_fixture()}
    end

    test "moves the results and the settings", %{from: from, to: to} do
      Overlap.save_results("a", %{}, 1000, [%{user_id: from.id, score: 5}])
      GameSettings.put(Scope.for_user(from), nil, "memory", %{"cards" => "16"})

      MovePlayer.user_to_user(from.id, to.id)

      assert Stats.games_of(:user_id, to.id) == %{"overlap" => 1}
      assert GameSettings.get(Scope.for_user(to), nil, "memory") == %{"cards" => "16"}
    end

    test "moves the ratings, but the rating of the user stays", %{from: from, to: to} do
      for {user, game, stars} <- [{from, "memory", 1}, {from, "trains", 2}, {to, "trains", 5}] do
        Repo.insert!(%Ratings.Rating{user_id: user.id, game: game, stars: stars})
      end

      MovePlayer.user_to_user(from.id, to.id)

      ratings = Repo.all(from r in Ratings.Rating, where: r.user_id == ^to.id)
      assert Map.new(ratings, &{&1.game, &1.stars}) == %{"memory" => 1, "trains" => 5}
    end

    test "keeps the best run of each campaign level", %{from: from, to: to} do
      # The first level has 8 cards
      Memory.Campaign.save_run(from.id, 1, 8)
      Memory.Campaign.save_run(to.id, 1, 4)
      Memory.Campaign.save_run(from.id, 2, 2)
      Trains.Campaign.save_run(from.id, 1, 1)
      Trains.Campaign.save_run(to.id, 1, 2)

      MovePlayer.user_to_user(from.id, to.id)

      memory =
        Repo.all(from l in Memory.CampaignLevel, where: l.user_id == ^to.id, order_by: l.level)

      assert [%{best_cleared: 8, completed_at: %DateTime{}}, %{best_cleared: 2}] = memory
      assert [%{best_correct: 2}] = Repo.all_by(Trains.CampaignLevel, user_id: to.id)
    end

    test "moves the follows in both directions", %{from: from, to: to} do
      [common, followed, follower] = for _ <- 1..3, do: user_fixture()
      for user <- [from, to], do: Friends.follow(user.id, common.id)
      Friends.follow(from.id, followed.id)
      Friends.follow(follower.id, from.id)
      Friends.follow(from.id, to.id)

      MovePlayer.user_to_user(from.id, to.id)
      Repo.delete!(from)

      assert Enum.sort(Friends.followed_ids(to.id)) == Enum.sort([common.id, followed.id])
      assert Friends.follower_ids(to.id) == [follower.id]
    end

    test "moves the notifications, but not the ones between the two users", %{
      from: from,
      to: to
    } do
      other = user_fixture()
      for user <- [from, to], do: Friends.follow(other.id, user.id)
      Notifications.lost_top(from.id, other.id, "memory", %{})
      Notifications.passed(other.id, from.id, "memory", %{})
      Notifications.lost_top(from.id, to.id, "memory", %{})

      MovePlayer.user_to_user(from.id, to.id)
      Repo.delete!(from)

      assert to.id |> Notifications.list() |> Enum.map(&{&1.kind, &1.actor_id}) |> Enum.sort() ==
               [followed: other.id, lost_top: other.id]

      assert [%{kind: :passed, actor_id: actor_id}] = Notifications.list(other.id)
      assert actor_id == to.id
    end

    test "moves the achievements and their notifications, but only one of each", %{
      from: from,
      to: to
    } do
      for user <- [from, to] do
        finish_games([user_id: user.id], ["memory", "trains", "echo"])
        Achievements.award_user(user.id)
      end

      finish_games([user_id: from.id], all_games())
      Achievements.award_user(from.id)

      MovePlayer.user_to_user(from.id, to.id)
      Repo.delete!(from)

      assert Enum.sort(Map.keys(Achievements.earned(to.id))) == [
               "grand-tour",
               "testing-the-waters"
             ]

      assert length(Notifications.list(to.id)) == 2
    end

    test "gives an achievement that only the results of both users reach", %{from: from, to: to} do
      finish_games([user_id: from.id], ["memory", "trains"])
      finish_games([user_id: to.id], ["echo"])

      MovePlayer.user_to_user(from.id, to.id)

      assert Map.keys(Achievements.earned(to.id)) == ["testing-the-waters"]
    end
  end
end
