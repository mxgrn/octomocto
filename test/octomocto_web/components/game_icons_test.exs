defmodule OctomoctoWeb.GameIconsTest do
  use ExUnit.Case, async: true

  alias OctomoctoWeb.GameIcons

  describe "data_url/1" do
    test "gives the image of the game as an SVG that an <img> can show" do
      "data:image/svg+xml;base64," <> data = GameIcons.data_url("trains")

      assert Base.decode64!(data) =~ ~s(<svg xmlns="http://www.w3.org/2000/svg")
    end
  end
end
