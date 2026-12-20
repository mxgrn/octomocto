defmodule OctomoctoWeb.HomeDailyChallengeTest do
  use OctomoctoWeb.ConnCase, async: true

  import Phoenix.LiveViewTest
  import Octomocto.AccountsFixtures

  alias Octomocto.DailyChallenge
  alias Octomocto.DailyChallenge.Day
  alias Octomocto.Memory.{Daily, Result, Store}
  alias Octomocto.Repo

  @config %{"theme" => "sushi", "set" => 2, "cards" => 24, "bombs" => 0, "max_errors" => nil}

  defp today, do: Date.utc_today()

  # The challenge of today, with some of its configuration changed
  defp challenge(changes \\ %{}) do
    Repo.insert!(%Day{date: today(), game: "memory", config: Map.merge(@config, changes)})
  end

  # A run of today
  defp run(attrs) do
    settings = Daily.result_settings(today(), 2, 24, 0)

    Repo.insert!(
      struct!(%Result{game_id: "game", settings: settings, score: 24, elapsed_ms: 1000}, attrs)
    )
  end

  test "shows the challenge of the day above the ongoing games", %{conn: conn} do
    challenge()

    {:ok, view, _html} = live(conn, ~p"/")

    assert has_element?(view, "#lobby > #daily-challenge:first-child")
    assert has_element?(view, "#daily-countdown")
    assert has_element?(view, "#daily-play")
    refute has_element?(view, "#daily-hearts")
    refute has_element?(view, "#daily-no-errors")
    refute has_element?(view, "#daily-hard")
  end

  test "shows hearts for a day that permits some errors", %{conn: conn} do
    challenge(%{"max_errors" => 2})

    {:ok, view, _html} = live(conn, ~p"/")

    assert has_element?(view, "#daily-hearts")
  end

  test "shows the words for a day that permits no errors", %{conn: conn} do
    challenge(%{"max_errors" => 0})

    {:ok, view, _html} = live(conn, ~p"/")

    assert has_element?(view, "#daily-no-errors")
    refute has_element?(view, "#daily-hearts")
  end

  test "marks a day with a hard theme", %{conn: conn} do
    challenge(%{"theme" => "cats"})

    {:ok, view, _html} = live(conn, ~p"/")

    assert has_element?(view, "#daily-hard")
  end

  test "an empty list invites the player to be the first", %{conn: conn} do
    challenge()

    {:ok, view, _html} = live(conn, ~p"/")

    assert has_element?(view, "#daily-empty")
  end

  test "Play starts a game of the day", %{conn: conn} do
    challenge(%{"max_errors" => 2})
    {:ok, view, _html} = live(conn, ~p"/")

    {:error, {:redirect, %{to: "/memory/" <> id}}} =
      view |> element("#daily-play") |> render_click()

    today = today()

    assert %{theme: "sushi", size: 24, needed: 1, daily: %{date: ^today, max_errors: 2}} =
             Store.read(id)
  end

  test "the list gets a run that a player finishes", %{conn: conn} do
    challenge()
    {:ok, view, _html} = live(conn, ~p"/")

    run(%{user_id: user_fixture().id})
    DailyChallenge.broadcast_result(today())

    assert has_element?(view, "#daily-result-1")
    refute has_element?(view, "#daily-empty")
  end

  describe "a guest" do
    setup %{conn: conn} do
      guest_id = Ecto.UUID.generate()
      Octomocto.Guests.save([%{guest_id: guest_id, name: "Zippy Sponge"}], DateTime.utc_now())
      %{conn: init_test_session(conn, %{"guest_id" => guest_id}), guest_id: guest_id}
    end

    test "with no run sees only the call to sign in", %{conn: conn} do
      challenge()

      {:ok, view, _html} = live(conn, ~p"/")

      assert has_element?(view, "#daily-guest #daily-sign-in")
      refute has_element?(view, "#daily-guest-position")
    end

    test "with a run sees the position that it would have", %{conn: conn, guest_id: guest_id} do
      challenge()
      run(%{user_id: user_fixture().id, elapsed_ms: 1000})
      run(%{guest_id: guest_id, elapsed_ms: 2000})

      {:ok, view, _html} = live(conn, ~p"/")

      assert has_element?(view, "#daily-guest-position", "#2")
    end
  end

  test "shows the accuracy of each result", %{conn: conn} do
    challenge()
    run(%{user_id: user_fixture().id, correct: 4, errors: 1})

    {:ok, view, _html} = live(conn, ~p"/")

    assert has_element?(view, "#daily-result-1 #daily-result-1-note", "80%")
  end

  test "shows no accuracy on a day that permits no errors", %{conn: conn} do
    challenge(%{"max_errors" => 0})
    run(%{user_id: user_fixture().id, correct: 4, errors: 0})

    {:ok, view, _html} = live(conn, ~p"/")

    assert has_element?(view, "#daily-result-1")
    refute has_element?(view, "#daily-result-1-note")
  end

  describe "a signed-in user" do
    setup :register_and_log_in_user

    test "in the top has one line in the list", %{conn: conn, user: user} do
      challenge()
      run(%{user_id: user.id})

      {:ok, view, _html} = live(conn, ~p"/")

      assert has_element?(view, "#daily-result-1[data-mine]")
      refute has_element?(view, "#daily-mine")
      refute has_element?(view, "#daily-guest")
    end

    test "below the top sees a cut and then the position", %{conn: conn, user: user} do
      challenge()
      for ms <- 1..5, do: run(%{user_id: user_fixture().id, elapsed_ms: ms * 1000})
      run(%{user_id: user.id, elapsed_ms: 9000})

      {:ok, view, _html} = live(conn, ~p"/")

      assert has_element?(view, "#daily-result-5")
      refute has_element?(view, "#daily-result-6")
      assert has_element?(view, "#daily-cut + #daily-mine", "6")
    end
  end
end
