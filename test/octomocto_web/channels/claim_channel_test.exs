defmodule OctomoctoWeb.ClaimChannelTest do
  use OctomoctoWeb.ChannelCase, async: true

  import Octomocto.ResultsFixtures

  alias Octomocto.NimbleMosaic
  alias OctomoctoWeb.{ClaimChannel, UserSocket}

  defp join_claims(assigns, lang \\ "en") do
    UserSocket
    |> socket(nil, Map.merge(%{user_id: nil, guest_id: nil}, assigns))
    |> subscribe_and_join(ClaimChannel, "claims", %{"locale" => lang})
  end

  test "gives the achievement that a guest reached a moment ago, in the language of the page" do
    guest_id = Ecto.UUID.generate()
    finish_games([guest_id: guest_id], ["memory", "trains", "echo"])

    {:ok, %{texts: [text], link: link}, _socket} = join_claims(%{guest_id: guest_id}, "de")

    assert text =~ "Testing the Waters"
    assert link == "Erstelle ein Konto, um es zu bekommen"
  end

  test "gives no achievement that the guest reached before the last game" do
    guest_id = Ecto.UUID.generate()
    an_hour_ago = DateTime.add(DateTime.utc_now(), -1, :hour)
    finish_games([guest_id: guest_id], ["memory", "trains", "echo"], an_hour_ago)

    assert {:ok, %{texts: []}, _socket} = join_claims(%{guest_id: guest_id})
  end

  # The browsers of Right on Track show the result before the server saves it
  test "sends the achievement when the results are saved after the join" do
    guest_id = Ecto.UUID.generate()
    finish_games([guest_id: guest_id], ["memory", "trains"])
    {:ok, %{texts: []}, _socket} = join_claims(%{guest_id: guest_id})

    guest = %{user_id: nil, guest_id: guest_id, name: "Brave Otter", score: 5}
    NimbleMosaic.save_results("a", %{}, 1000, [guest])

    assert_push "claims", %{texts: [_text]}
  end

  test "a user has nothing to claim" do
    assert {:error, %{reason: "not_found"}} = join_claims(%{user_id: 1})
  end
end
