defmodule OctomoctoWeb.MemoryThemePickerLiveTest do
  use OctomoctoWeb.ConnCase, async: true

  import Phoenix.LiveViewTest

  test "the theme picker marks only a hard theme as hard", %{conn: conn} do
    {:ok, view, _html} = live(conn, ~p"/memory?theme=snowflakes")

    assert has_element?(view, "#theme-snowflakes-hard")
    refute has_element?(view, "#theme-sushi-hard")
  end
end
