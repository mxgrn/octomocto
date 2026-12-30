defmodule OctomoctoWeb.DailyHistoryLiveTest do
  use OctomoctoWeb.ConnCase, async: true

  import Phoenix.LiveViewTest
  import Octomocto.AccountsFixtures

  alias Octomocto.DailyChallenge.Day
  alias Octomocto.Memory.{Daily, Result}
  alias Octomocto.Repo

  @config %{"theme" => "sushi", "set" => 2, "cards" => 24, "bombs" => 0, "max_errors" => nil}

  defp ago(days), do: Date.add(Date.utc_today(), -days)

  defp challenge(date),
    do: Repo.insert!(%Day{date: date, game: "memory", config: @config})

  defp run(date, user, elapsed_ms) do
    Repo.insert!(%Result{
      game_id: "game",
      settings: Daily.result_settings(date, 2, 24, 0),
      score: 24,
      elapsed_ms: elapsed_ms,
      user_id: user.id
    })
  end

  describe "the list" do
    test "the daily card links to it", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/")

      assert {:ok, list, _html} =
               view |> element("#daily-history") |> render_click() |> follow_redirect(conn)

      assert has_element?(list, "#daily-history-empty")
    end

    test "the daily card on a German page links to the German list", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/de")

      assert has_element?(view, ~s(#daily-history[href="/de/daily"]))
    end

    test "a row opens its day", %{conn: conn} do
      challenge(ago(1))
      {:ok, view, _html} = live(conn, ~p"/daily")

      assert {:ok, day, _html} =
               view
               |> element("#daily-#{ago(1)}-link")
               |> render_click()
               |> follow_redirect(conn, ~p"/daily/#{to_string(ago(1))}")

      assert has_element?(day, "#daily-day-empty")
    end

    test "a row shows the number of players of a day with results", %{conn: conn} do
      for days <- 1..2, do: challenge(ago(days))
      for ms <- [1000, 2000], do: run(ago(1), user_fixture(), ms)

      {:ok, view, _html} = live(conn, ~p"/daily")

      assert has_element?(view, "#daily-#{ago(1)}-total", "2 players")
      refute has_element?(view, "#daily-#{ago(2)}-total")
    end

    test "Show more adds the older days", %{conn: conn} do
      for days <- 1..31, do: challenge(ago(days))
      {:ok, view, _html} = live(conn, ~p"/daily")

      assert has_element?(view, "#daily-#{ago(30)}")
      refute has_element?(view, "#daily-#{ago(31)}")

      view |> element("#daily-history-more") |> render_click()

      assert has_element?(view, "#daily-#{ago(31)}")
      refute has_element?(view, "#daily-history-more")
    end
  end

  describe "a signed-in user" do
    setup :register_and_log_in_user

    setup %{user: user} do
      challenge(ago(1))
      run(ago(1), user_fixture(), 1000)
      run(ago(1), user, 2000)
      :ok
    end

    test "sees the winner and the own position in the list", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/daily")

      assert has_element?(view, "#daily-#{ago(1)}-winner", "0:01.0")
      assert has_element?(view, "#daily-#{ago(1)}-mine", "#2")
    end

    test "sees the own line marked on the page of the day", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/daily/#{to_string(ago(1))}")

      assert has_element?(view, "#daily-day-result-2[data-mine]")
      refute has_element?(view, "#daily-day-result-1[data-mine]")
    end
  end

  describe "the page of a day" do
    test "the arrows go to the days before and after", %{conn: conn} do
      for days <- 1..2, do: challenge(ago(days))
      run(ago(1), user_fixture(), 1000)
      {:ok, view, _html} = live(conn, ~p"/daily/#{to_string(ago(1))}")

      refute has_element?(view, "#daily-day-next")
      view |> element("#daily-day-previous") |> render_click()

      assert_patch(view, ~p"/daily/#{to_string(ago(2))}")
      refute has_element?(view, "#daily-day-result-1")
      refute has_element?(view, "#daily-day-previous")
      assert has_element?(view, "#daily-day-next")
    end

    test "is not there for today, a day with no challenge, or a wrong date", %{conn: conn} do
      challenge(ago(0))

      for date <- [ago(0), ~D[2020-01-01], "sushi"] do
        assert_raise OctomoctoWeb.NotFoundError, fn ->
          live(conn, ~p"/daily/#{to_string(date)}")
        end
      end
    end
  end
end
