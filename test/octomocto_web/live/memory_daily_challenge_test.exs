defmodule OctomoctoWeb.MemoryDailyChallengeTest do
  use OctomoctoWeb.ConnCase

  import Phoenix.LiveViewTest
  import Octomocto.GameHelpers

  alias Octomocto.Memory
  alias Octomocto.Memory.Store

  # The card is in the left column on an extra large screen ("daily-side"),
  # and above the results on a smaller screen ("daily")
  for path <- ["/memory?players=1", "/memory/campaign", "/memory/lobby"] do
    test "#{path} shows the challenge of the day", %{conn: conn} do
      {:ok, view, _html} = live(conn, unquote(path))

      assert has_element?(view, "#daily-side-challenge")
      assert has_element?(view, "#daily-challenge")
    end
  end

  test "Play starts a game of the day", %{conn: conn} do
    {:ok, view, _html} = live(conn, ~p"/memory?players=1")

    {:error, {:live_redirect, %{to: "/memory/" <> id}}} =
      view |> element("#daily-side-play") |> render_click()

    today = Date.utc_today()
    assert %{daily: %{date: ^today}} = Store.read(id)
  end

  test "the page of the settings of a match has no challenge", %{conn: conn} do
    id = "game-#{System.unique_integer([:positive])}"
    pid = start_supervised!(memory_game(id, players: 2))
    {:ok, first, _} = Memory.join(id)
    {:ok, _, _} = Memory.join(id)

    # The first player turns all pairs, so the turn does not change
    for {_image, pair} <-
          Enum.group_by(Enum.with_index(:sys.get_state(pid).cards), &elem(&1, 0).image),
        {_card, i} <- pair,
        do: Memory.flip(id, first, i)

    token = Phoenix.Token.sign(OctomoctoWeb.Endpoint, "memory player", {id, first})

    {:ok, view, _html} =
      conn |> put_connect_params(%{"match_token" => token}) |> live(~p"/memory?match=#{id}")

    assert has_element?(view, "#match-score")
    refute has_element?(view, "#daily-side-challenge")
    refute has_element?(view, "#daily-challenge")
  end
end
