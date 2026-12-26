defmodule Octomocto.Repo.Migrations.AddGuestIdToUsersTokens do
  use Ecto.Migration

  def change do
    alter table(:users_tokens) do
      # The guest who asked for the sign-in link. Not a reference: a guest
      # gets a row only after the first finished game.
      add :guest_id, :uuid
    end
  end
end
