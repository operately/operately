defmodule Operately.Application do
  # See https://hexdocs.pm/elixir/Application.html
  # for more information on OTP Applications
  @moduledoc false

  use Application

  @impl true
  def start(_type, _args) do
    children = [
      OperatelyWeb.Telemetry,
      Operately.Repo,
      Operately.RateLimit,
      Operately.ProductReleases.Cache,
      {Oban, Application.fetch_env!(:operately, Oban)},
      {Finch, name: Operately.Finch},
      {Phoenix.PubSub,
       [
         name: Operately.PubSub,
         adapter: Operately.PubSub.PostgresPubSub
       ]},
      Operately.SecurityLimits.Cache,
      # Accept requests only after their dependencies start; stop serving first on shutdown.
      OperatelyWeb.Endpoint
    ]

    children = dev_children() ++ children

    :ok = Oban.Telemetry.attach_default_logger()
    :ok = Operately.Observability.setup()

    if Operately.Sentry.enabled?() do
      :ok = Operately.Sentry.setup_logger_handler()
      :ok = Operately.Sentry.attach_oban_handler()
    end

    # See https://hexdocs.pm/elixir/Supervisor.html
    # for other strategies and supported options
    opts = [strategy: :one_for_one, name: Operately.Supervisor]
    Supervisor.start_link(children, opts)
  end

  if Application.compile_env(:operately, [OperatelyWeb.Endpoint, :code_reloader], false) do
    defp dev_children do
      [{OperatelyWeb.DevChecks, &subscribe_to_edits/0}]
    end

    defp subscribe_to_edits do
      if monitor = Process.whereis(:phoenix_live_reload_file_monitor) do
        :ok = FileSystem.subscribe(monitor)
        monitor
      end
    end
  else
    defp dev_children, do: []
  end

  # Tell Phoenix to update the endpoint configuration
  # whenever the application is updated.
  @impl true
  def config_change(changed, _new, removed) do
    OperatelyWeb.Endpoint.config_change(changed, removed)
    :ok
  end
end
