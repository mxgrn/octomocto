defmodule Octomocto.Repo.Migrations.CreateDailyChallenges do
  use Ecto.Migration

  def change do
    # The challenge of one UTC day: a game with its configuration
    create table(:daily_challenges) do
      add :date, :date, null: false
      # The id of the game on the front page, for example "memory"
      add :game, :string, null: false
      add :config, :map, null: false

      timestamps(type: :utc_datetime_usec, updated_at: false)
    end

    create unique_index(:daily_challenges, [:date])
  end
end
