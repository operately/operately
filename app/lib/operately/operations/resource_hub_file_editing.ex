defmodule Operately.Operations.ResourceHubFileEditing do
  alias Ecto.Multi
  alias Operately.Repo
  alias Operately.Activities
  alias Operately.ResourceHubs.Parent
  alias Operately.ResourceHubs.File
  alias Operately.Search.ResourceHubIndex

  def run(author, file, attrs) do
    changeset =
      File.changeset(file, %{
        name: attrs.name,
        description: attrs.description
      })
      |> Operately.Blobs.Attachments.track(author)

    Multi.new()
    |> Multi.update(:file, changeset, stale_error_field: :id, force: true)
    |> ResourceHubIndex.enqueue_resource(:search_file, :file, fn changes -> changes.file.id end)
    |> Multi.run(:file_with_node, fn _, changes ->
      file = Map.put(changes.file, :node, file.node)
      {:ok, file}
    end)
    |> Activities.insert_sync(author.id, :resource_hub_file_edited, fn _changes ->
      %{
        resource_hub_id: file.resource_hub.id,
        node_id: file.node_id,
        file_id: file.id,
        old_name: file.name,
        new_name: attrs.name
      }
      |> Map.merge(Parent.parent_fields(file.resource_hub))
    end)
    |> Repo.transaction()
    |> OperatelyWeb.Api.Subscriptions.ProjectUpdated.broadcast_result(file.resource_hub.project_id)
    |> case do
      {:error, :file, %{errors: [id: {_, [stale: true]}]}, _} -> {:error, :not_found}
      result -> Repo.extract_result(result, :file_with_node)
    end
  end
end
