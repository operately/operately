defmodule Operately.Operations.ResourceHubParentFolderEditing do
  alias Ecto.Multi
  alias Operately.{Activities, Repo, ResourceHubs}
  alias Operately.Repo.Locking
  alias Operately.ResourceHubs.{FolderCycle, Node, Parent}

  def run(author, resource, new_folder_id) do
    Multi.new()
    # Keep the tree stable while rechecking the source and destination.
    |> Multi.run(:hub, fn repo, _ -> Locking.lock_for_update(repo, resource.resource_hub) end)
    |> Multi.run(:destination, fn repo, %{hub: hub} -> ResourceHubs.verify_parent_folder(repo, hub.id, new_folder_id) end)
    |> Multi.run(:current_node, fn repo, _ -> Locking.lock_for_update(repo, resource.node) end)
    |> Multi.update(:node, fn %{current_node: node} -> move_changeset(node, new_folder_id) end)
    |> Activities.insert_sync(author.id, :resource_hub_parent_folder_edited, fn %{node: node, hub: hub} ->
      %{
        resource_hub_id: hub.id,
        node_id: node.id,
        new_folder_id: node.parent_folder_id,
        resource_id: resource.id,
        resource_type: Atom.to_string(node.type),
      }
      |> Map.merge(Parent.parent_fields(hub))
    end)
    |> Repo.transaction()
    |> OperatelyWeb.Api.Subscriptions.ProjectUpdated.broadcast_result(resource.resource_hub.project_id)
    |> case do
      {:error, _step, reason, _changes} -> {:error, reason}
      result -> result
    end
  rescue
    error in Postgrex.Error ->
      if FolderCycle.postgres_cycle_error?(error) do
        changeset = move_changeset(resource.node, new_folder_id)
        {:error, FolderCycle.add_changeset_error(changeset)}
      else
        reraise error, __STACKTRACE__
      end
  end

  defp move_changeset(node, folder_id), do: Node.changeset(node, %{parent_folder_id: folder_id})
end
