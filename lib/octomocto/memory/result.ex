defmodule Octomocto.Memory.Result do
  @moduledoc """
  The result of one player in one finished Memory field. All rows of a field
  have the same `game_id`, `settings` and `elapsed_ms`. The `settings` tell
  which results can be compared, for example
  `%{"set" => 2, "cards" => 16, "players" => 1}`. A run of the campaign
  also has its `"campaign"` level, and it can stop at an error: then the
  score is the cards that the player cleared. A field of a local game (all
  players on one device) has `"local" => true`, and its rows have no user
  and no guest: they are only for the count of the games. The theme is not
  in the settings: it does not change how hard the game is. It is in
  `theme`, to see which themes are popular. It is nil in the results from
  before the theme.

  The `correct` and `errors` flips give the accuracy of the player (see
  `Octomocto.Memory.accuracy/1`). They are nil in the results from before
  the accuracy.

  A run of the daily challenge has its day in the settings as `"daily"`,
  for example `"2026-12-20"` (see `Octomocto.Memory.Daily`). Thus it is
  only in the list of its day, not in the lists of the settings page.
  """
  use Ecto.Schema

  schema "match_results" do
    field :game_id, :string
    field :settings, :map
    field :theme, :string
    field :score, :integer
    field :elapsed_ms, :integer
    field :correct, :integer
    field :errors, :integer
    belongs_to :user, Octomocto.Accounts.User
    belongs_to :guest, Octomocto.Guests.Guest, type: :binary_id

    timestamps(type: :utc_datetime_usec, updated_at: false)
  end
end
