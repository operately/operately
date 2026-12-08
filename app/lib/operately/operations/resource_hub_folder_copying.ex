defmodule Operately.Operations.ResourceHubFolderCopying do
  import Ecto.Query, only: [from: 2]

  alias Ecto.Multi
  alias Operately.{Repo, Activities}
  alias Operately.ResourceHubs.{Folder, Parent, ResourceHub}
  alias Operately.Search.ResourceHubIndex
  alias Operately.Operations.ResourceHubFolderCopying.{
    Folders,
    Nodes,
    Resources,
    SubscriptionsLists,
    Subscriptions,
  }

  def run(author, folder, dest_resource_hub, attrs) do
    Multi.new()
    |> Multi.run(:scope, fn repo, _ -> lock_copy_scope(repo, folder, dest_resource_hub, attrs[:parent_folder_id]) end)
    |> Multi.run(:folder_and_nodes, fn _, _ ->
      Folders.copy(folder, dest_resource_hub, attrs)
    end)
    |> Multi.run(:nodes, fn _, changes ->
      {_, nodes} = changes.folder_and_nodes
      Nodes.copy(nodes, dest_resource_hub)
    end)
    |> Multi.run(:nodes_with_subscription_lists, fn _, changes ->
      SubscriptionsLists.copy(changes.nodes)
    end)
    |> Multi.run(:nodes_with_subscriptions, fn _, changes ->
      Subscriptions.copy(changes.nodes_with_subscription_lists)
    end)
    |> Multi.run(:resources, fn _, changes ->
      Resources.copy(changes.nodes_with_subscriptions)
    end)
    |> Multi.run(:updated_subscription_lists, fn _, changes ->
      SubscriptionsLists.update_parent_ids(changes.resources)
    end)
    |> Multi.run(:new_folder, fn _, changes ->
      {new_folder, _} = changes.folder_and_nodes
      {:ok, new_folder}
    end)
    |> ResourceHubIndex.enqueue_folder_tree(:search_folder_tree, fn changes -> changes.new_folder.id end)
    |> insert_activity(author, folder, dest_resource_hub)
    |> Repo.transaction()
    |> OperatelyWeb.Api.Subscriptions.ProjectUpdated.broadcast_result(dest_resource_hub.project_id)
    |> case do
      {:error, :scope, :not_found, _} -> {:error, :not_found}
      result -> Repo.extract_result(result, :new_folder)
    end
  end

  defp lock_copy_scope(repo, folder, destination, parent_folder_id) do
    hub_ids = Enum.uniq([folder.resource_hub.id, destination.id])
    locked_hubs = repo.all(from h in ResourceHub, where: h.id in ^hub_ids, order_by: h.id, select: h.id, lock: "FOR KEY SHARE")
    folder_ids = [folder.id, parent_folder_id] |> Enum.reject(&is_nil/1) |> Enum.uniq()
    folder_count = repo.aggregate(from(f in Folder, where: f.id in ^folder_ids), :count)

    if length(locked_hubs) == length(hub_ids) and folder_count == length(folder_ids), do: {:ok, :available}, else: {:error, :not_found}
  end

  defp insert_activity(multi, author, folder, dest_resource_hub) do
    multi
    |> Activities.insert_sync(author.id, :resource_hub_folder_copied, fn changes ->
      %{
        resource_hub_id: dest_resource_hub.id,
        node_id: changes.new_folder.node_id,
        folder_id: changes.new_folder.id,
        original_folder: %{
          resource_hub_id: folder.resource_hub.id,
          node_id: folder.node_id,
          folder_id: folder.id,
        }
        |> Map.merge(Parent.parent_fields(folder.resource_hub)),
      }
      |> Map.merge(Parent.parent_fields(dest_resource_hub))
    end)
  end
end
