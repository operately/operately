defmodule OperatelyWeb.Api.Types.IdTest do
  use ExUnit.Case, async: true

  alias Operately.ShortUuid
  alias OperatelyWeb.Api
  alias OperatelyWeb.Api.Types.Id
  alias TurboConnect.Plugs.ParseInputs

  test "rejects non-string IDs with the same error as a malformed string" do
    assert {:error, reason} = Id.decode("invalid!")

    for value <- [[], [ShortUuid.generate()], %{}, 1, 1.5, true, false] do
      assert {:error, ^reason} = Id.decode(value)
    end
  end

  test "accepts canonical, short and prefixed IDs and preserves optional values" do
    uuid = Ecto.UUID.generate()
    short_id = ShortUuid.encode!(uuid)

    assert Id.decode(uuid) == {:ok, uuid}
    assert Id.decode(short_id) == {:ok, uuid}
    assert Id.decode("my-task-#{short_id}") == {:ok, uuid}
    assert Id.decode(nil) == {:ok, nil}
    assert Id.decode("") == {:ok, nil}
  end

  test "both APIs halt with 400 for an array in a scalar ID or an invalid list element" do
    id = ShortUuid.generate()

    for api <- [Api.Internal, Api.External],
        inputs <- [%{"id" => []}, %{"id" => id, "assignee_ids" => [id, [id]]}] do
      conn = parse_task_inputs(api, inputs)

      assert conn.halted
      assert conn.status == 400
    end
  end

  test "malformed string IDs still return 404" do
    conn = parse_task_inputs(Api.Internal, %{"id" => "invalid!"})

    assert conn.halted
    assert conn.status == 404
  end

  test "valid ID lists are decoded in order" do
    ids = [Ecto.UUID.generate(), Ecto.UUID.generate()]
    conn = parse_task_inputs(Api.External, %{"id" => ShortUuid.generate(), "assignee_ids" => Enum.map(ids, &ShortUuid.encode!/1)})

    refute conn.halted
    assert conn.assigns.turbo_inputs.assignee_ids == ids
  end

  defp parse_task_inputs(api, inputs) do
    path = if api == Api.Internal, do: "/api/v2/tasks/create", else: "/api/external/v1/tasks/create"

    Plug.Test.conn(:post, path, inputs)
    |> Plug.Conn.assign(:turbo_req_handler, Api.Tasks.Create)
    |> Plug.Conn.assign(:turbo_api, api)
    |> Plug.Conn.assign(:turbo_req_type, :mutation)
    |> ParseInputs.call([])
  end
end
