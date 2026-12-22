defmodule Octomocto.Repo.Migrations.CreateTrafficHourlyCounts do
  use Ecto.Migration

  def change do
    # The number of requests of one IP with one user agent in one UTC hour,
    # from all nodes. The primary key starts with the hour, for the reads of a
    # period and the delete of old rows.
    create table(:traffic_hourly_counts, primary_key: false) do
      add :hour, :utc_datetime, primary_key: true
      add :ip, :text, primary_key: true
      # Empty for a request without a user agent
      add :user_agent, :text, primary_key: true
      add :last_path, :text, null: false
      add :count, :integer, null: false
    end
  end
end
