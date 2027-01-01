defmodule Octomocto.Memory.ThemesTest do
  use ExUnit.Case, async: true

  alias Octomocto.Memory.Themes

  defp names(date), do: date |> Themes.list() |> Enum.map(& &1.name)

  test "list/1 has a theme only in its season" do
    assert names(~D[2027-01-14]) |> Enum.filter(&(&1 =~ "christmas")) == ["christmas_26"]
    assert names(~D[2027-01-15]) |> Enum.filter(&(&1 =~ "christmas")) == []
    assert names(~D[2027-12-25]) |> Enum.filter(&(&1 =~ "christmas")) == ["christmas_27"]
  end

  test "list/1 has a theme with a season without a year each year" do
    assert "childrens_day" in names(~D[2027-05-25])
    refute "childrens_day" in names(~D[2027-06-08])
    assert "childrens_day" in names(~D[2028-06-01])
  end

  test "in_season?/2 without a year: each year, also into the next year" do
    season = {{12, 1}, {1, 14}}

    refute Themes.in_season?(season, ~D[2026-11-30])
    assert Themes.in_season?(season, ~D[2026-12-01])
    assert Themes.in_season?(season, ~D[2027-01-14])
    refute Themes.in_season?(season, ~D[2027-01-15])
    assert Themes.in_season?(season, ~D[2027-12-01])
  end

  test "in_season?/2 with a year in the first day: to the nearest last day after it" do
    season = {{2027, 12, 1}, {1, 14}}

    refute Themes.in_season?(season, ~D[2027-11-30])
    assert Themes.in_season?(season, ~D[2027-12-01])
    assert Themes.in_season?(season, ~D[2028-01-14])
    refute Themes.in_season?(season, ~D[2028-01-15])
  end

  test "in_season?/2 with a year in the last day: from the nearest first day before it" do
    season = {{12, 1}, {2028, 1, 14}}

    refute Themes.in_season?(season, ~D[2027-11-30])
    assert Themes.in_season?(season, ~D[2027-12-01])
    assert Themes.in_season?(season, ~D[2028-01-14])
    refute Themes.in_season?(season, ~D[2028-12-01])
  end

  test "in_season?/2 with a year in the first day and no last day: from that day, with no end" do
    season = {{2027, 3, 1}, nil}

    refute Themes.in_season?(season, ~D[2027-02-28])
    assert Themes.in_season?(season, ~D[2027-03-01])
    assert Themes.in_season?(season, ~D[2030-01-01])
  end

  test "in_season?/2 with a list: in each season of the list" do
    seasons = [{{3, 1}, {5, 31}}, {{9, 1}, {11, 30}}]

    assert Themes.in_season?(seasons, ~D[2027-03-01])
    refute Themes.in_season?(seasons, ~D[2027-06-01])
    assert Themes.in_season?(seasons, ~D[2027-11-30])
    refute Themes.in_season?(seasons, ~D[2027-12-01])
  end

  test "list/1 has the themes of opposite seasons at the same time" do
    themes = ~w(winter spring summer autumn)
    shown = fn date -> Enum.filter(themes, &(&1 in names(date))) end

    assert shown.(~D[2027-01-15]) == ~w(winter summer)
    assert shown.(~D[2027-04-15]) == ~w(spring autumn)
    assert shown.(~D[2027-07-15]) == ~w(winter summer)
    assert shown.(~D[2027-10-15]) == ~w(spring autumn)
  end

  test "visible?/2 is false for a theme out of its season" do
    assert Themes.visible?("christmas_26", ~D[2026-12-25])
    refute Themes.visible?("christmas_26", ~D[2027-06-01])
  end

  test "by_use/1 puts the new themes first, then the most used themes, and keeps the order of the others" do
    names = %{"flags" => 1, "cats" => 3} |> Themes.by_use() |> Enum.map(& &1.name)

    {new, others} =
      Themes.list()
      |> Enum.reject(&(&1.name in ["cats", "flags"]))
      |> Enum.split_with(& &1[:new])

    assert names == Enum.map(new, & &1.name) ++ ["cats", "flags"] ++ Enum.map(others, & &1.name)
  end
end
