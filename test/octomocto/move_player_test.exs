defmodule Octomocto.MovePlayerTest do
  use Octomocto.DataCase, async: true

  import Octomocto.AccountsFixtures

  alias Octomocto.Accounts.Scope
  alias Octomocto.Guests.Guest
  alias Octomocto.{Banners, GameSettings, MovePlayer, NimbleMosaic, Overlap, Stats}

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
  end
end
