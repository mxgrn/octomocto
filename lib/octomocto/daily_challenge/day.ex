defmodule Octomocto.DailyChallenge.Day do
  @moduledoc """
  The daily challenge of one UTC day: the `game` (its id on the front
  page, for example "memory") and its `config`, which only the game knows
  (see `Octomocto.Memory.Daily`). The row is made one time and never
  changes, so that a deploy cannot change the challenge of a day.
  """
  use Ecto.Schema

  schema "daily_challenges" do
    field :date, :date
    field :game, :string
    field :config, :map

    timestamps(type: :utc_datetime_usec, updated_at: false)
  end
end
