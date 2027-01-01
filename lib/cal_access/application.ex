defmodule CalAccess.Application do
  # See https://elixir.hexdocs.pm/Application.html
  # for more information on OTP Applications
  @moduledoc false

  use Application

  @impl true
  def start(_type, _args) do
    children = [
      CalAccessWeb.Telemetry,
      CalAccess.Repo,
      # Temporary: warms the OS page cache and query planner once, right
      # after Repo starts, then exits. Never blocks the Endpoint starting.
      {Task, &CalAccess.Warmup.run/0},
      {DNSCluster, query: Application.get_env(:cal_access, :dns_cluster_query) || :ignore},
      {Phoenix.PubSub, name: CalAccess.PubSub},
      # Start a worker by calling: CalAccess.Worker.start_link(arg)
      # {CalAccess.Worker, arg},
      # Start to serve requests, typically the last entry
      CalAccessWeb.Endpoint
    ]

    # See https://elixir.hexdocs.pm/Supervisor.html
    # for other strategies and supported options
    opts = [strategy: :one_for_one, name: CalAccess.Supervisor]
    Supervisor.start_link(children, opts)
  end

  # Tell Phoenix to update the endpoint configuration
  # whenever the application is updated.
  @impl true
  def config_change(changed, _new, removed) do
    CalAccessWeb.Endpoint.config_change(changed, removed)
    :ok
  end
end
