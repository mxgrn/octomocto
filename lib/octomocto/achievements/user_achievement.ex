defmodule Octomocto.Achievements.UserAchievement do
  @moduledoc """
  An achievement that the user has. The `achievement` is an id of
  `Octomocto.Achievements.all/0`. The `earned_at` is the time when the user
  finished the last necessary game, which can be before the row was made.
  """
  use Ecto.Schema

  schema "user_achievements" do
    field :user_id, :id
    field :achievement, :string
    field :earned_at, :utc_datetime_usec
  end
end
