defmodule Octomocto.NotificationsTest do
  use Octomocto.DataCase, async: true

  import Octomocto.AccountsFixtures

  import Ecto.Query

  alias Octomocto.{Friends, Notifications, Repo}
  alias Octomocto.Notifications.Broadcast

  setup do
    %{follower: user_fixture().id, user: user_fixture().id}
  end

  test "a follow notifies the followed user", %{follower: follower, user: user} do
    Notifications.subscribe(user)

    Friends.follow(follower, user)

    assert_receive {:unread_notifications, 1}
    assert [%{kind: :followed, actor_id: ^follower}] = Notifications.list(user)
  end

  test "mark_seen/1 makes all notifications read", %{follower: follower, user: user} do
    Friends.follow(follower, user)

    Notifications.mark_seen(user)

    assert Notifications.unread_count(user) == 0
  end

  test "an unfollow removes an unread notification", %{follower: follower, user: user} do
    Friends.follow(follower, user)

    Friends.unfollow(follower, user)

    assert Notifications.unread_count(user) == 0
    Friends.follow(follower, user)
    assert Notifications.unread_count(user) == 1
  end

  test "a second follow after a read one does not notify again",
       %{follower: follower, user: user} do
    Friends.follow(follower, user)
    Notifications.mark_seen(user)
    Friends.unfollow(follower, user)

    assert Notifications.list(user) == []
    Friends.follow(follower, user)

    assert Notifications.unread_count(user) == 0
    assert [_read] = Notifications.list(user)
  end

  test "the friends from a shared game link get no notifications",
       %{follower: creator, user: user} do
    Friends.maybe_record(%{
      creator: "a",
      players: %{"a" => %{user_id: creator}, "b" => %{user_id: user}}
    })

    assert Notifications.unread_count(user) == 0
    assert Notifications.unread_count(creator) == 0
  end

  describe "a lost first place" do
    @settings %{"perks" => true, "players" => 1}

    test "a new #1 of the Best results notifies the old #1", %{follower: rival, user: user} do
      graze(user, 10)
      Notifications.subscribe(user)

      graze(rival, 20)

      assert_receive {:unread_notifications, 1}

      assert [%{kind: :lost_top, actor_id: ^rival, game: "graze", settings: @settings}] =
               Notifications.list(user)
    end

    test "a better result of the #1 notifies nobody", %{user: user} do
      graze(user, 10)

      graze(user, 20)

      assert Notifications.list(user) == []
    end

    test "a result below #1 notifies nobody", %{follower: rival, user: user} do
      graze(user, 20)

      graze(rival, 10)

      assert Notifications.list(user) == []
    end

    test "each new push notifies again", %{follower: rival, user: user} do
      graze(user, 10)
      graze(rival, 20)
      graze(user, 30)

      graze(rival, 40)

      assert [_, _] = Notifications.list(user)
    end

    test "a first place in a game that the site no longer has does not show",
         %{follower: rival, user: user} do
      Notifications.lost_top(user, rival, "removed-game", %{})

      assert Notifications.list(user) == []
      assert Notifications.unread_count(user) == 0
    end

    test "a campaign run notifies nobody", %{follower: rival, user: user} do
      settings = %{
        "switch_count" => 6,
        "trains_per_house" => 2,
        "pace" => "normal",
        "players" => 1,
        "campaign" => 1
      }

      Octomocto.Trains.save_results("a", settings, 5, [%{user_id: user}])

      Octomocto.Trains.save_results("b", settings, 9, [%{user_id: rival}])

      assert Notifications.list(user) == []
    end

    test "a run of the daily challenge notifies nobody", %{follower: rival, user: user} do
      settings = %{"set" => 2, "cards" => 16, "players" => 1, "daily" => "2027-07-10"}
      player = %{name: nil, guest_id: nil, score: 16, correct: 8, errors: 0}

      Octomocto.Memory.save_results("a", settings, "sushi", 2000, [
        Map.put(player, :user_id, user)
      ])

      Octomocto.Memory.save_results("b", settings, "sushi", 1000, [
        Map.put(player, :user_id, rival)
      ])

      assert Notifications.list(user) == []
    end

    defp graze(user_id, score) do
      Octomocto.Graze.save_results("game", @settings, 0, [
        %{user_id: user_id, score: score, survived_ms: 1000}
      ])
    end
  end

  describe "a followed user passes the result" do
    setup %{user: user} do
      graze(user_fixture().id, 100)
      graze(user, 20)
      followed = user_fixture().id
      Friends.follow(user, followed)
      %{followed: followed}
    end

    test "a better result notifies the follower", %{user: user, followed: followed} do
      Notifications.subscribe(user)

      graze(followed, 30)

      assert_receive {:unread_notifications, 1}

      assert [%{kind: :passed, actor_id: ^followed, game: "graze", settings: @settings}] =
               Notifications.list(user)
    end

    test "a worse result notifies nobody", %{user: user, followed: followed} do
      graze(followed, 10)

      assert Notifications.list(user) == []
    end

    test "a better result of a user who was already ahead notifies nobody",
         %{user: user, followed: followed} do
      graze(followed, 30)
      Notifications.mark_seen(user)

      graze(followed, 40)

      assert Notifications.unread_count(user) == 0
    end

    test "a user who is not followed notifies nobody", %{user: user} do
      graze(user_fixture().id, 30)

      assert Notifications.list(user) == []
    end

    test "a new #1 notifies only of the lost first place", %{follower: other, user: user} do
      Friends.follow(user, other)

      graze(user, 200)
      graze(other, 300)

      assert [%{kind: :lost_top}] = Notifications.list(user)
    end

    test "a result from the same field notifies nobody", %{user: user, followed: followed} do
      Octomocto.Graze.save_results("game", @settings, 0, [
        %{user_id: user, score: 10, survived_ms: 1000},
        %{user_id: followed, score: 30, survived_ms: 1000}
      ])

      assert Notifications.list(user) == []
    end
  end

  describe "broadcasts" do
    test "a broadcast notifies the users who signed up before it", %{user: user} do
      Notifications.subscribe_broadcasts()

      {:ok, broadcast} = Notifications.create_broadcast(%{text: "New game"})

      assert_receive :broadcast_added
      assert Notifications.unread_count(user) == 1
      assert [%Broadcast{id: id}] = Notifications.list(user)
      assert id == broadcast.id
    end

    test "a user does not get the broadcasts from before the signup" do
      {:ok, broadcast} = Notifications.create_broadcast(%{text: "Old news"})
      backdate(broadcast)

      user = user_fixture().id

      assert Notifications.unread_count(user) == 0
      assert Notifications.list(user) == []
    end

    test "mark_seen/1 also makes the broadcasts read", %{user: user} do
      Notifications.create_broadcast(%{text: "New game"})

      Notifications.mark_seen(user)

      assert Notifications.unread_count(user) == 0
    end

    test "a guest gets the broadcasts after the given time" do
      {:ok, broadcast} = Notifications.create_broadcast(%{text: "New game"})
      before = DateTime.add(broadcast.inserted_at, -1, :second)

      assert Notifications.guest_unread_count(before, nil) == 1
      assert Notifications.guest_unread_count(broadcast.inserted_at, nil) == 0
      assert [%Broadcast{}] = Notifications.guest_list(before, nil)
      assert Notifications.guest_list(broadcast.inserted_at, nil) == []
    end

    test "a test broadcast goes only to the admins", %{user: user} do
      admin = user_fixture() |> Ecto.Changeset.change(role: :admin) |> Repo.update!()

      {:ok, broadcast} = Notifications.send_test_broadcast(%Broadcast{}, %{text: "New game"})
      before = DateTime.add(broadcast.inserted_at, -1, :second)

      assert Notifications.unread_count(admin.id) == 1
      assert Notifications.unread_count(user) == 0
      assert Notifications.guest_unread_count(before, nil) == 0
      assert Notifications.guest_list(before, nil) == []
    end

    test "a test broadcast sent to all gets the new text and time", %{user: user} do
      {:ok, test} = Notifications.send_test_broadcast(%Broadcast{}, %{text: "Typo"})
      backdate(test)
      test = Repo.reload!(test)

      {:ok, broadcast} = Notifications.send_broadcast(test, %{text: "Fixed"})

      assert broadcast.id == test.id
      assert broadcast.status == :sent
      assert DateTime.after?(broadcast.inserted_at, test.inserted_at)
      assert [%Broadcast{text: "Fixed"}] = Notifications.list(user)
    end

    test "a broadcast to the users does not go to the guests", %{user: user} do
      {:ok, broadcast} = Notifications.create_broadcast(%{text: "Hi", audience: :users})
      before = DateTime.add(broadcast.inserted_at, -1, :second)

      assert Notifications.unread_count(user) == 1
      assert Notifications.guest_unread_count(before, nil) == 0
    end

    test "a broadcast to the guests does not go to the users", %{user: user} do
      {:ok, broadcast} = Notifications.create_broadcast(%{text: "Hi", audience: :guests})
      before = DateTime.add(broadcast.inserted_at, -1, :second)

      assert Notifications.unread_count(user) == 0
      assert Notifications.guest_unread_count(before, nil) == 1
    end

    test "a test to the guests goes to the admins" do
      admin = user_fixture() |> Ecto.Changeset.change(role: :admin) |> Repo.update!()

      Notifications.send_test_broadcast(%Broadcast{}, %{text: "Hi", audience: :guests})

      assert Notifications.unread_count(admin.id) == 1
    end

    test "a change of a sent broadcast keeps the audience" do
      {:ok, broadcast} = Notifications.create_broadcast(%{text: "Hi", audience: :users})

      {:ok, broadcast} =
        Notifications.update_broadcast(broadcast, %{text: "Hello", audience: :guests})

      assert %{text: "Hello", audience: :users} = broadcast
    end

    test "a broadcast can have more than one line" do
      assert {:ok, %{text: "a\nb"}} = Notifications.create_broadcast(%{text: "a\nb"})
    end
  end

  defp backdate(broadcast) do
    Repo.update_all(from(b in Broadcast, where: b.id == ^broadcast.id),
      set: [inserted_at: DateTime.add(DateTime.utc_now(), -1, :day)]
    )
  end
end
