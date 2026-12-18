defmodule OperatelyWeb.Api.Documents.SaveRecovery do
  use Gettext, backend: OperatelyWeb.Gettext
  use TurboConnect.Mutation
  use OperatelyWeb.Api.Helpers

  alias Operately.Operations.ResourceHubDocumentRecoverySaving
  alias Operately.ResourceHubs
  alias Operately.ResourceHubs.{Document, Permissions, ResourceHub}

  inputs do
    field? :document_id, :id, null: true
    field? :resource_hub_id, :id, null: true
    field? :folder_id, :id, null: true
    field? :revision, :string, null: true
    field :snapshot, :string, null: true
  end

  outputs do
    field :revision, :string, null: true
  end

  def call(conn, inputs) do
    Action.new()
    |> run(:me, fn -> find_me(conn) end)
    |> run(:resource, fn ctx -> find_resource(ctx.me, inputs) end)
    |> run(:permissions, fn ctx ->
      Permissions.check(ctx.resource.request_info.access_level, required_permission(ctx.resource), company_read_only: company_read_only(conn))
    end)
    |> run(:parent_folder, fn ctx -> ResourceHubs.validate_parent_folder(ctx.me, inputs[:resource_hub_id], inputs[:folder_id]) end)
    |> run(:operation, fn ctx -> ResourceHubDocumentRecoverySaving.run(ctx.me, ctx.parent_folder || ctx.resource, inputs[:revision], inputs.snapshot) end)
    |> respond()
  end

  defp respond(result) do
    case result do
      {:ok, ctx} -> {:ok, %{revision: ctx.operation}}
      {:error, :resource, %{error: :bad_request}} -> {:error, :bad_request}
      {:error, :resource, _} -> {:error, :not_found}
      {:error, :permissions, _} -> {:error, :forbidden}
      {:error, :parent_folder, _} -> {:error, :not_found}
      {:error, :operation, %{error: :stale_revision}} ->
        {:error, :bad_request, gettext("Your private copy changed elsewhere."), %{reason: "stale_revision"}}
      {:error, :operation, %{error: %Ecto.Changeset{}}} -> {:error, :bad_request}
      _ -> {:error, :internal_server_error}
    end
  end

  defp find_resource(me, inputs) do
    case {inputs[:document_id], inputs[:resource_hub_id], inputs[:folder_id]} do
      {id, nil, nil} when is_binary(id) -> Document.get(me, id: id)
      {nil, id, _} when is_binary(id) -> ResourceHub.get(me, id: id)
      _ -> {:error, :bad_request}
    end
  end

  defp required_permission(%Document{}), do: :can_edit_document
  defp required_permission(%ResourceHub{}), do: :can_create_document
end
