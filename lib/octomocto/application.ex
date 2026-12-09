defmodule Octomocto.Application do
  # See https://elixir.hexdocs.pm/Application.html
  # for more information on OTP Applications
  @moduledoc false

  use Application

  @impl true
  def start(_type, _args) do
    # Sends the crashes of processes to Sentry
    :logger.add_handler(:sentry_handler, Sentry.LoggerHandler, %{
      config: %{metadata: [:file, :line]}
    })

    topologies = Application.get_env(:libcluster, :topologies, [])
    hosts = topologies[:default][:config][:hosts] || []

    children = [
      OctomoctoWeb.Telemetry,
      Octomocto.Repo,
      {Cluster.Supervisor, [topologies, [name: Octomocto.ClusterSupervisor]]},
      # Before the endpoint: a new node gets the Nimble Mosaic, trains, Memory, Set,
      # sudoku, Echo, Mahjong, Overlap, Snap, Afterglow, Ink Trail, Schulte, Graze and Whack games from the
      # other node before it serves requests.
      {Mnesiac.Supervisor, [hosts, [name: Octomocto.MnesiacSupervisor]]},
      {Phoenix.PubSub, name: Octomocto.PubSub},
      # After the PubSub, because it subscribes to the finished games
      Octomocto.Stats.Counter,
      Octomocto.Blocklist.Cache,
      Octomocto.RecentRequests,
      Octomocto.Lobby.Watchers,
      Octomocto.OnlineUsers,
      Octomocto.Visitors,
      {DynamicSupervisor, name: Octomocto.Afterglow.GameSupervisor},
      {DynamicSupervisor, name: Octomocto.InkTrail.GameSupervisor},
      {DynamicSupervisor, name: Octomocto.Afterglow.TurnSupervisor},
      {DynamicSupervisor, name: Octomocto.Astronaut.GameSupervisor},
      {DynamicSupervisor, name: Octomocto.Echo.GameSupervisor},
      {DynamicSupervisor, name: Octomocto.Graze.GameSupervisor},
      {DynamicSupervisor, name: Octomocto.Whack.GameSupervisor},
      {DynamicSupervisor, name: Octomocto.Mahjong.GameSupervisor},
      {DynamicSupervisor, name: Octomocto.Memory.GameSupervisor},
      {DynamicSupervisor, name: Octomocto.Overlap.GameSupervisor},
      {DynamicSupervisor, name: Octomocto.NimbleMosaic.GameSupervisor},
      {DynamicSupervisor, name: Octomocto.Schulte.GameSupervisor},
      {DynamicSupervisor, name: Octomocto.SetGame.GameSupervisor},
      {DynamicSupervisor, name: Octomocto.Snap.GameSupervisor},
      {DynamicSupervisor, name: Octomocto.Sudoku.GameSupervisor},
      {DynamicSupervisor, name: Octomocto.Trains.GameSupervisor},
      {Task.Supervisor, name: Octomocto.TaskSupervisor},
      # Start a worker by calling: Octomocto.Worker.start_link(arg)
      # {Octomocto.Worker, arg},
      # Start to serve requests, typically the last entry
      OctomoctoWeb.Endpoint
    ]

    # See https://elixir.hexdocs.pm/Supervisor.html
    # for other strategies and supported options
    opts = [strategy: :one_for_one, name: Octomocto.Supervisor]
    Supervisor.start_link(children, opts)
  end

  # Tell Phoenix to update the endpoint configuration
  # whenever the application is updated.
  @impl true
  def config_change(changed, _new, removed) do
    OctomoctoWeb.Endpoint.config_change(changed, removed)
    :ok
  end
end
