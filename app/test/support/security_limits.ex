defmodule Operately.Support.SecurityLimits do
  alias Operately.SecurityLimits.Cache

  # Only for synchronous tests. Exercise a threshold with a handful of requests.
  def override(attrs) do
    preserve_snapshot()
    :persistent_term.put(Cache, struct!(Cache.get(), attrs))
  end

  def preserve_snapshot do
    previous = Cache.get()
    ExUnit.Callbacks.on_exit(fn -> :persistent_term.put(Cache, previous) end)
  end

  # Runs in a separate BEAM with its own PubSub listener and persistent terms.
  def start_reader(config, schema) do
    for app <- [:ecto_sql, :postgrex, :phoenix_pubsub], do: {:ok, _} = Application.ensure_all_started(app)

    config = Keyword.merge(config, pool: DBConnection.ConnectionPool, pool_size: 1, parameters: [search_path: schema], log: false)
    Application.put_env(:operately, Operately.Repo, config)
    Application.put_env(:operately, OperatelyWeb.Endpoint, pubsub_server: Operately.PubSub)
    Application.put_env(:operately, :security_limits_refresh_interval, :infinity)

    children = [Operately.Repo, {Phoenix.PubSub, name: Operately.PubSub, adapter: Operately.PubSub.PostgresPubSub}, Cache]
    {:ok, supervisor} = Supervisor.start_link(children, strategy: :one_for_one)
    Process.unlink(supervisor)
    :ok
  end
end
