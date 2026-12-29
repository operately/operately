defmodule Operately.PubSub.PostgresPubSubTest do
  use Operately.DataCase

  alias Operately.PubSub.PostgresPubSub

  test "broadcast/4 delivers a remote notification after commit" do
    topic = "pubsub:#{Ecto.UUID.generate()}"
    message = %Phoenix.Socket.Broadcast{topic: topic, event: "new_message", payload: %{hello: "world"}}
    :ok = OperatelyWeb.Endpoint.subscribe(topic)

    # Publish as another node. Only the application's Postgres listener can deliver this message.
    Ecto.Adapters.SQL.Sandbox.unboxed_run(Repo, fn ->
      assert :ok = PostgresPubSub.broadcast(:RemoteAdapter, topic, message, nil)
    end)

    assert_receive ^message, 2_000
  end

  test "operately endpoint is able to broadcast messages to the channel" do
    OperatelyWeb.Endpoint.subscribe("some:example:channel")
    OperatelyWeb.Endpoint.broadcast("some:example:channel", "new_message", %{hello: "world"})

    assert_receive %Phoenix.Socket.Broadcast{
      topic: "some:example:channel", 
      event: "new_message", 
      payload: %{hello: "world"}
    }
  end
end
