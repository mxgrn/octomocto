defmodule Octomocto.Memory.ThemesTest do
  use ExUnit.Case, async: true

  alias Octomocto.Memory.Themes

  test "by_use/1 puts the new themes first, then the most used themes, and keeps the order of the others" do
    names = %{"space" => 1, "cats" => 3} |> Themes.by_use() |> Enum.map(& &1.name)

    {new, others} =
      Themes.list()
      |> Enum.reject(&(&1.name in ["cats", "space"]))
      |> Enum.split_with(& &1[:new])

    assert names == Enum.map(new, & &1.name) ++ ["cats", "space"] ++ Enum.map(others, & &1.name)
  end
end
