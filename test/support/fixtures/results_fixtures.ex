defmodule Octomocto.ResultsFixtures do
  @moduledoc """
  This module defines test helpers for creating the results of finished
  games directly in the database.
  """
  alias Octomocto.{Guests, Repo, Stats}

  @doc "The ids of all games, as on the front page."
  def all_games, do: Stats.result_schemas() |> Map.keys() |> Enum.sort()

  @doc """
  Saves one result of the player (`user_id: id` or `guest_id: id`) in each
  of the `games`, at the time `at`.
  """
  def finish_games(player, games, at \\ DateTime.utc_now())

  def finish_games([guest_id: id], games, at) do
    Guests.save([%{guest_id: id, name: "Brave Otter"}], at)
    insert_results(%{guest_id: id}, games, at)
  end

  def finish_games([user_id: id], games, at), do: insert_results(%{user_id: id}, games, at)

  # `struct/2` skips the fields that the results of a game do not have
  defp insert_results(player, games, at) do
    for game <- games do
      %{game_id: "a", settings: %{}, theme: "sea", score: 1, elapsed_ms: 1, best_level: 1}
      |> Map.merge(%{perfect: 0, correct: 0, errors: 0, inserted_at: at})
      |> Map.merge(player)
      |> then(&struct(Map.fetch!(Stats.result_schemas(), game), &1))
      |> Repo.insert!()
    end
  end
end
