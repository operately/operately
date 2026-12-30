defmodule OperatelyWeb.Api.ResourceHubs.Search do
  @moduledoc """
  Searches indexed, visible content inside one resource hub.
  """

  use TurboConnect.Query
  use OperatelyWeb.Api.EndpointHelpers

  alias Operately.ResourceHubs.ResourceHub
  alias Operately.Search
  alias OperatelyWeb.Api.Serializer

  inputs do
    field :resource_hub_id, :id, null: false
    field :query, :string, null: false
  end

  outputs do
    field :nodes, list_of(:resource_hub_node), null: false
  end

  def call(conn, inputs) do
    with {:ok, hub} <- ResourceHub.get(me(conn), id: inputs.resource_hub_id) do
      nodes = hub |> Search.search_resource_hub(inputs.query) |> Serializer.serialize(company: company(conn))
      {:ok, %{nodes: nodes}}
    else
      {:error, :not_found} -> {:error, :not_found}
      _ -> {:error, :internal_server_error}
    end
  end
end
