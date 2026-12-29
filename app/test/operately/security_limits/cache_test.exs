defmodule Operately.SecurityLimits.CacheTest do
  use ExUnit.Case, async: false

  alias Operately.{Repo, SecurityLimits}
  alias Operately.SecurityLimits.Cache

  test "a committed update reloads another instance over PostgreSQL with polling disabled" do
    previous = Cache.get()
    on_exit(fn -> :persistent_term.put(Cache, previous) end)

    # NOTIFY only reaches other connections after commit. Keep the committed
    # changes in a private schema so the shared test site's limits never change.
    schema = "limits_" <> Base.encode16(:crypto.strong_rand_bytes(8), case: :lower)

    Ecto.Adapters.SQL.Sandbox.unboxed_run(Repo, fn ->
      Repo.query!("CREATE SCHEMA #{schema}")

      try do
        Repo.query!("CREATE TABLE #{schema}.security_limits AS TABLE public.security_limits")
        Repo.query!("SET search_path TO #{schema}")
        peer = start_reader(schema)
        initial = SecurityLimits.get!()
        assert :peer.call(peer, Cache, :get, []) == initial

        assert {:ok, saved} = SecurityLimits.update(initial.version, %{SecurityLimits.defaults() | requests_per_ip: 700})
        assert await_snapshot(peer, saved, 100) == saved
      after
        Repo.query!("RESET search_path")
        Repo.query!("DROP SCHEMA #{schema} CASCADE")
      end
    end)
  end

  defp await_snapshot(peer, expected, attempts) do
    case :peer.call(peer, Cache, :get, []) do
      ^expected ->
        expected

      snapshot when attempts == 0 ->
        snapshot

      _ ->
        Process.sleep(20)
        await_snapshot(peer, expected, attempts - 1)
    end
  end

  defp start_reader(schema) do
    {:ok, peer, _} = :peer.start(%{connection: :standard_io, args: [~c"+S", ~c"1:1"]})
    on_exit(fn -> :peer.stop(peer) end)
    :ok = :peer.call(peer, :code, :add_paths, [:code.get_path()])
    {:ok, _} = :peer.call(peer, :application, :ensure_all_started, [:elixir])
    :ok = :peer.call(peer, Operately.Support.SecurityLimits, :start_reader, [Repo.config(), schema])
    peer
  end
end
