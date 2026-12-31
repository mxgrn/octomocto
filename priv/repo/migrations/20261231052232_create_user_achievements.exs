defmodule Octomocto.Repo.Migrations.CreateUserAchievements do
  use Ecto.Migration

  def change do
    # The achievements of each user (see `Octomocto.Achievements`)
    create table(:user_achievements) do
      add :user_id, references(:users, on_delete: :delete_all), null: false
      # The id of the achievement, for example "grand-tour"
      add :achievement, :string, null: false
      # When the user finished the last necessary game
      add :earned_at, :utc_datetime_usec, null: false
    end

    create unique_index(:user_achievements, [:user_id, :achievement])

    # A notification about an achievement has no actor
    alter table(:notifications) do
      modify :actor_id, :bigint, null: true, from: {:bigint, null: false}
      add :achievement, :string
    end
  end
end
