defmodule Octomocto.Notifications.Notification do
  @moduledoc """
  A notification to the user `user_id`. The `actor` is the user who did
  the thing, or nil. The text comes from the `kind` when a page shows it (see
  `Octomocto.Notifications`).

  The kinds:

    * `:followed`: the actor follows the user.
    * `:lost_top`: the actor took the first place of the user in the Best
      results of the `game` with the `settings` of the results.
    * `:passed`: the user follows the actor, and the actor got a better
      result than the user in the Best results of the `game` with the
      `settings`.
    * `:achievement`: the user got the `achievement`, an id of
      `Octomocto.Achievements.all/0`. It has no actor.
  """
  use Ecto.Schema

  schema "notifications" do
    field :user_id, :id
    field :kind, Ecto.Enum, values: [:followed, :lost_top, :passed, :achievement]
    field :game, :string
    field :settings, :map
    field :achievement, :string
    belongs_to :actor, Octomocto.Accounts.User

    timestamps(type: :utc_datetime_usec, updated_at: false)
  end
end
