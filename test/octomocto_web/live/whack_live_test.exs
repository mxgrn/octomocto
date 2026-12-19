defmodule OctomoctoWeb.WhackLiveTest do
  use OctomoctoWeb.ConnCase

  test "the settings page is open to search engines", %{conn: conn} do
    document = conn |> get(~p"/whack") |> html_response(200) |> LazyHTML.from_document()

    assert Enum.empty?(LazyHTML.query(document, ~s|meta[name="robots"]|))
  end
end
