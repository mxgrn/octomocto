defmodule OctomoctoWeb.MemorySettingsLiveTest do
  use OctomoctoWeb.ConnCase, async: true

  import Phoenix.LiveViewTest

  # Each combination of the settings has its own URL. With links, a crawler
  # finds new URLs almost without end.
  test "the settings are buttons, with no links for a crawler to follow", %{conn: conn} do
    {:ok, view, _html} = live(conn, ~p"/memory?theme=sushi&players=1")

    refute has_element?(view, "#memory-settings a")

    view |> element("button#players-2") |> render_click()
    assert has_element?(view, "#players-2[aria-current]")

    view |> element("button#cards-more") |> render_click()
    assert has_element?(view, "#cards-count", "18")

    view |> element("button#theme-random") |> render_click()

    assert_patch(
      view,
      ~p"/memory?#{[theme: "random", set: "pairs", cards: 18, players: 2]}"
    )
  end
end
