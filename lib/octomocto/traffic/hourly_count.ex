defmodule Octomocto.Traffic.HourlyCount do
  @moduledoc """
  The number of requests of one IP with one user agent in one UTC hour. The
  `user_agent` is empty for requests without one. See `Octomocto.Traffic`.
  """
  use Ecto.Schema

  @primary_key false
  schema "traffic_hourly_counts" do
    field :hour, :utc_datetime, primary_key: true
    field :ip, :string, primary_key: true
    field :user_agent, :string, primary_key: true
    field :last_path, :string
    field :count, :integer
  end
end
