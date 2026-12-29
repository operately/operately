defmodule Operately.PubSub.PostgresPubSubTest do
  use Operately.DataCase

  alias Operately.PubSub.PostgresPubSub
  alias OperatelyWeb.Endpoint
  alias Phoenix.Socket.Broadcast

  setup do
    topic = "pubsub:#{Ecto.UUID.generate()}"
    :ok = Endpoint.subscribe(topic)
    {:ok, topic: topic}
  end

  test "broadcast delivers locally once and still receives committed remote messages", %{topic: topic} do
    local = %Broadcast{topic: topic, event: "local", payload: %{hello: "world"}}
    remote = %Broadcast{topic: topic, event: "remote", payload: %{hello: "world"}}

    Ecto.Adapters.SQL.Sandbox.unboxed_run(Repo, fn ->
      assert :ok = Endpoint.broadcast(topic, local.event, local.payload)

      # PostgreSQL delivers notifications in commit order. The remote message
      # confirms the listener has processed the local notification.
      assert :ok = PostgresPubSub.broadcast(:RemoteAdapter, topic, remote, nil)
    end)

    assert_receive ^local, 2_000
    assert_receive ^remote, 2_000
    refute_received ^local
  end

  test "API broadcasts wait for the surrounding transaction to commit", %{topic: topic} do
    Ecto.Adapters.SQL.Sandbox.unboxed_run(Repo, fn ->
      Repo.transaction(fn ->
        OperatelyWeb.ApiSocket.broadcast!(topic)
        refute_received %Broadcast{topic: ^topic}
      end)

      assert_receive %Broadcast{topic: ^topic, event: "event", payload: %{}}, 2_000
    end)
  end

  test "direct broadcasts reach only the addressed instance", %{topic: topic} do
    here = Phoenix.PubSub.node_name(Operately.PubSub)
    elsewhere = PostgresPubSub.node_name(:RemoteAdapter)
    local = %Broadcast{topic: topic, event: "local", payload: %{hello: "world"}}
    remote = %Broadcast{topic: topic, event: "remote", payload: %{hello: "world"}}

    Ecto.Adapters.SQL.Sandbox.unboxed_run(Repo, fn ->
      assert :ok = Phoenix.PubSub.direct_broadcast(elsewhere, Operately.PubSub, topic, remote)
      assert :ok = Phoenix.PubSub.direct_broadcast(here, Operately.PubSub, topic, local)
    end)

    assert_receive ^local, 2_000
    refute_received ^remote
  end
end
