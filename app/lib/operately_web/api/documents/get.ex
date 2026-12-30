defmodule OperatelyWeb.Api.Documents.Get do
  @moduledoc """
  Retrieves a document by ID with optional related data.
  """

  use TurboConnect.Query
  use OperatelyWeb.Api.EndpointHelpers

  alias Operately.ResourceHubs.Document
  alias Operately.Notifications.UnreadNotificationsLoader

  inputs do
    field :id, :id, null: false
    field? :include_author, :boolean, null: true
    field? :include_space, :boolean, null: true
    field? :include_project, :boolean, null: true
    field? :include_goal, :boolean, null: true
    field? :include_resource_hub, :boolean, null: true
    field? :include_parent_folder, :boolean, null: true
    field? :include_reactions, :boolean, null: true
    field? :include_permissions, :boolean, null: true
    field? :include_subscriptions_list, :boolean, null: true
    field? :include_potential_subscribers, :boolean, null: true
    field? :include_edit_subscribers, :boolean, null: true
    field? :include_unread_notifications, :boolean, null: true
    field? :include_path_to_document, :boolean, null: true
    field? :include_versions_count, :boolean, null: true
  end

  outputs do
    field :document, :resource_hub_document, null: false
  end

  def call(conn, inputs) do
    Action.new()
    |> run(:me, fn -> find_me(conn) end)
    |> run(:document, fn ctx -> load(ctx, inputs, company_read_only(conn)) end)
    |> run(:serialized, fn ctx -> {:ok, %{document: Serializer.serialize(ctx.document, level: :full)}} end)
    |> respond()
  end

  defp respond(result) do
    case result do
      {:ok, ctx} -> {:ok, ctx.serialized}
      {:error, :document, _} -> {:error, :not_found}
      _ -> {:error, :internal_server_error}
    end
  end

  def load(ctx, inputs, company_read_only) do
    Document.get(ctx.me, id: inputs.id, opts: [
      preload: preload(inputs),
      after_load: after_load(inputs, ctx.me, company_read_only),
    ])
  end

  def preload(inputs) do
    Inputs.parse_includes(inputs, [
      include_author: :author,
      include_reactions: [reactions: :person],
      include_parent_folder: [node: [parent_folder: :node]],
      include_space: :space,
      include_project: [project: :group],
      include_subscriptions_list: :subscription_list,
      include_resource_hub: :resource_hub,
      include_goal: [goal: :group],
      always_include: :node,
    ])
  end

  defp after_load(inputs, me, company_read_only) do
    Inputs.parse_includes(inputs, [
      include_permissions: &Document.set_permissions(&1, company_read_only),
      include_unread_notifications: UnreadNotificationsLoader.load(me),
      include_potential_subscribers: &Document.load_potential_subscribers/1,
      include_edit_subscribers: &Document.load_edit_subscribers/1,
      include_path_to_document: &Document.find_path_to_document/1,
      include_versions_count: &Document.load_versions_count/1,
    ])
  end
end
