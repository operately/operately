defmodule OperatelyWeb.Api.Wrappers.DocsAndFiles.CreateLink do
  @moduledoc """
  Creates a new link in a Docs & Files hub.

  Select a hub with resource_hub_id, or derive it from folder_id where supported.
  A space_id alone selects its default resource hub. Supplied parent selectors
  must match the selected hub. Results include the resolved resource_hub_id.
  """

  use TurboConnect.Mutation
  use OperatelyWeb.Api.EndpointHelpers

  alias OperatelyWeb.Api.Wrappers.DocsAndFiles.HubScope
  alias OperatelyWeb.Api.Links.Create, as: LinkCreate

  inputs do
    field? :resource_hub_id, :id, null: true
    field? :space_id, :id, null: true
    field? :project_id, :id, null: true
    field? :goal_id, :id, null: true
    field? :folder_id, :id, null: true
    field :name, :string, null: false
    field :url, :string, null: false
    field? :description, :json, null: false
    field :type, :resource_hub_link_type, null: false
    field? :send_notifications_to_everyone, :boolean, null: false, default: false, external_default: true
    field? :subscriber_ids, list_of(:id), null: false, default: []
  end

  outputs do
    field :resource_hub_id, :id, null: false
    field :link, :resource_hub_link, null: false
  end

  def call(conn, inputs) do
    with {:ok, internal_inputs} <- to_internal_inputs(conn, inputs) do
      LinkCreate.call(conn, internal_inputs)
      |> HubScope.with_resolved_hub(internal_inputs.resource_hub_id)
    end
  end

  defp to_internal_inputs(conn, inputs) do
    with {:ok, me} <- find_me(conn),
         {:ok, internal_inputs} <- HubScope.to_resource_hub_inputs(me, inputs) do
      {:ok, internal_inputs}
    end
  end
end
