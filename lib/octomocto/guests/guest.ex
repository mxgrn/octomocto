defmodule Octomocto.Guests.Guest do
  @moduledoc """
  A guest that finished a game or closed a banner. The `id` is the guest id in the session
  (see `OctomoctoWeb.GuestName`). The `name` is the guest name when the
  guest was first saved, as text: a later change of the word lists
  in `Octomocto.GuestName` does not change it. The `locale` is the first
  language of the browser, for example "pt-BR", from the last finished
  game (see `Octomocto.Locales`).

  Use a guest only for statistics and for the names in the results. Never
  use it for authentication or access: a guest is not a user. Guest names
  are not unique.

  When the guest registers, the results move to the user, and the row of
  the guest is deleted (see `Octomocto.MovePlayer`).
  """
  use Ecto.Schema

  @primary_key {:id, :binary_id, autogenerate: false}

  schema "guests" do
    field :name, :string
    field :locale, :string
    # The id in the URL of the profile page (see `Octomocto.PublicId`).
    # `Octomocto.Guests.save/2` sets it, because `insert_all` does not
    # autogenerate.
    field :public_id, :string

    timestamps(type: :utc_datetime_usec, updated_at: false)
  end
end
