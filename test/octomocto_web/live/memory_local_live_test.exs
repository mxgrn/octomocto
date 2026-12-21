defmodule OctomoctoWeb.MemoryLocalLiveTest do
  use OctomoctoWeb.ConnCase

  import Phoenix.LiveViewTest

  alias Octomocto.Memory.Store

  test "the Local option also sets 2 players for a game of one player", %{conn: conn} do
    {:ok, view, _html} = live(conn, ~p"/memory?players=1")

    view |> element("#visibility-local") |> render_click()

    assert has_element?(view, "#visibility-local[aria-current]")
    assert has_element?(view, "#players-2[aria-current]")
  end

  test "the Local option keeps a number of players above 1", %{conn: conn} do
    {:ok, view, _html} = live(conn, ~p"/memory?players=3")

    view |> element("#visibility-local") |> render_click()

    assert has_element?(view, "#players-3[aria-current]")
  end

  test "one player makes a local game private", %{conn: conn} do
    {:ok, view, _html} = live(conn, ~p"/memory?players=2&visibility=local")

    view |> element("#players-1") |> render_click()

    assert has_element?(view, "#visibility-private[aria-current]")
  end

  test "new game starts a local game", %{conn: conn} do
    {:ok, view, _html} = live(conn, ~p"/memory?players=3&visibility=local")

    {:error, {:live_redirect, %{to: "/memory/" <> id}}} =
      view |> element("#new-game") |> render_click()

    assert %{local: true, public: false, needed: 3} = Store.read(id)
  end

  test "the settings link of a local game selects Local", %{conn: conn} do
    {:ok, view, _html} = live(conn, ~p"/memory?players=2&visibility=local")

    {:error, {:live_redirect, %{to: "/memory/" <> id}}} =
      view |> element("#new-game") |> render_click()

    path = OctomoctoWeb.MemoryLive.settings_path("en", Store.read(id))
    {:ok, view, _html} = live(conn, path)

    assert has_element?(view, "#visibility-local[aria-current]")
  end
end
