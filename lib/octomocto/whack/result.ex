defmodule Octomocto.Whack.Result do
  @moduledoc """
  The result of one player in one finished Whack field: the `score`. All
  rows of a field have the same `game_id` and `settings`, for example
  `%{"players" => 2}`.
  """
  use Ecto.Schema

  schema "whack_results" do
    field :game_id, :string
    field :settings, :map
    field :score, :integer
    belongs_to :user, Octomocto.Accounts.User
    belongs_to :guest, Octomocto.Guests.Guest, type: :binary_id

    timestamps(type: :utc_datetime_usec, updated_at: false)
  end
end
