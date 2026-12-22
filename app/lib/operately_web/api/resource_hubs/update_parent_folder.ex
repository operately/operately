defmodule OperatelyWeb.Api.ResourceHubs.UpdateParentFolder do
  @moduledoc """
  Updates the parent folder of a Docs & Files item.
  """

  use Gettext, backend: OperatelyWeb.Gettext
  use TurboConnect.Mutation
  use OperatelyWeb.Api.Helpers

  alias Operately.ResourceHubs.{Folder, Document, File, Link, Permissions}
  alias Operately.Operations.ResourceHubParentFolderEditing

  inputs do
    field :resource_id, :id, null: false
    field :resource_type, :string, null: false
    field? :new_folder_id, :id, null: true
  end

  outputs do
    field :success, :boolean, null: false
  end

  def call(conn, inputs) do
    Action.new()
    |> run(:me, fn -> find_me(conn) end)
    |> run(:resource, fn ctx -> find_resource(ctx.me, inputs.resource_id, inputs.resource_type) end)
    |> run(:permissions, fn ctx -> Permissions.check(ctx.resource.request_info.access_level, :can_edit_parent_folder, company_read_only: company_read_only(conn)) end)
    |> run(:parent_folder, fn ctx -> Operately.ResourceHubs.validate_parent_folder(ctx.me, ctx.resource.node.resource_hub_id, inputs[:new_folder_id]) end)
    |> run(:operation, fn ctx -> ResourceHubParentFolderEditing.run(ctx.me, ctx.resource, inputs.new_folder_id) end)
    |> run(:result, fn -> {:ok, %{success: true}} end)
    |> respond()
  end

  defp respond(result) do
    case result do
      {:ok, ctx} -> {:ok, ctx.result}
      {:error, :resource, %{error: :invalid_resource_type}} -> {:error, :bad_request}
      {:error, :resource, _} -> {:error, :not_found}
      {:error, :parent_folder, _} -> {:error, :not_found}
      {:error, :permissions, _} -> {:error, :forbidden}
      {:error, :operation, %{error: :not_found}} -> {:error, :not_found}
      {:error, :operation, %{error: %Ecto.Changeset{} = changeset}} ->
        {:error, :bad_request, changeset_error_message(changeset)}

      {:error, :operation, _} -> {:error, :internal_server_error}
      _ -> {:error, :internal_server_error}
    end
  end

  defp find_resource(me, id, "document") do
    Document.get(me, id: id, opts: [preload: [:node, :resource_hub]])
  end

  defp find_resource(me, id, "folder") do
    Folder.get(me, id: id, opts: [preload: [:node, :resource_hub]])
  end

  defp find_resource(me, id, "file") do
    File.get(me, id: id, opts: [preload: [:node, :resource_hub]])
  end

  defp find_resource(me, id, "link") do
    Link.get(me, id: id, opts: [preload: [:node, :resource_hub]])
  end

  defp find_resource(_me, _id, _resource_type) do
    {:error, :invalid_resource_type}
  end

  defp changeset_error_message(%Ecto.Changeset{} = changeset) do
    case Enum.find_value(changeset.errors, fn
           {:parent_folder_id, {message, _}} -> message
           _ -> nil
         end) do
      nil -> gettext("Invalid folder move")
      message -> Operately.I18n.ValidationErrors.translate({message, []})
    end
  end
end
