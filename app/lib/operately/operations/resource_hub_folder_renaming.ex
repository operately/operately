defmodule Operately.Operations.ResourceHubFolderRenaming do
  alias Ecto.Multi
  alias Operately.Repo
  alias Operately.Activities
  alias Operately.Repo.Locking
  alias Operately.ResourceHubs.{Folder, Parent}
  alias Operately.Search.ResourceHubIndex

  def run(author, folder, new_name) do
    Multi.new()
    |> Multi.run(:current, fn repo, _ -> Locking.lock_for_update(repo, folder) end)
    |> Multi.update(:folder, fn %{current: current} -> Folder.changeset(current, %{name: new_name}) end)
    |> ResourceHubIndex.enqueue_resource(:search_folder, :folder, fn changes -> changes.folder.id end)
    |> Activities.insert_sync(author.id, :resource_hub_folder_renamed, fn %{current: folder} ->
      %{
        resource_hub_id: folder.resource_hub.id,
        node_id: folder.node.id,
        folder_id: folder.id,
        old_name: folder.name,
        new_name: new_name
      }
      |> Map.merge(Parent.parent_fields(folder.resource_hub))
    end)
    |> Repo.transaction()
    |> OperatelyWeb.Api.Subscriptions.ProjectUpdated.broadcast_result(folder.resource_hub.project_id)
    |> case do
      {:error, :current, :not_found, _} -> {:error, :not_found}
      result -> result
    end
  end
end
