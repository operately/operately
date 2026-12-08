defmodule Operately.Operations.ResourceHubParentFolderEditing do
  alias Ecto.Multi
  alias Operately.Repo
  alias Operately.Repo.Locking
  alias Operately.Activities
  alias Operately.ResourceHubs.{FolderCycle, Node, Parent}

  def run(author, resource, new_folder_id) do
    changeset = Node.changeset(resource.node, %{parent_folder_id: new_folder_id})

    try do
      Multi.new()
      # Serialize moves with hub deletion before changing which nodes are at the root.
      |> Multi.run(:hub, fn repo, _ -> Locking.lock_for_update(repo, resource.resource_hub) end)
      |> Multi.update(:node, changeset, stale_error_field: :id, force: true)
      |> Activities.insert_sync(author.id, :resource_hub_parent_folder_edited, fn _changes ->
        %{
          resource_hub_id: resource.node.resource_hub_id,
          node_id: resource.node.id,
          new_folder_id: new_folder_id,
          resource_id: resource.id,
          resource_type: Atom.to_string(resource.node.type),
        }
        |> Map.merge(Parent.parent_fields(resource.resource_hub))
      end)
      |> Repo.transaction()
      |> OperatelyWeb.Api.Subscriptions.ProjectUpdated.broadcast_result(resource.resource_hub.project_id)
      |> handle_transaction_result(changeset)
    rescue
      e in Postgrex.Error ->
        if FolderCycle.postgres_cycle_error?(e) do
          {:error, FolderCycle.add_changeset_error(changeset)}
        else
          reraise e, __STACKTRACE__
        end
    end
  end

  defp handle_transaction_result({:ok, result}, _changeset), do: {:ok, result}

  defp handle_transaction_result({:error, :hub, :not_found, _changes}, _changeset), do: {:error, :not_found}

  defp handle_transaction_result({:error, :node, %{errors: [id: {_, [stale: true]}]}, _}, _changeset), do: {:error, :not_found}

  defp handle_transaction_result({:error, :node, %{errors: [parent_folder_id: {_, [constraint: :foreign, constraint_name: "resource_nodes_folder_id_fkey"]}]}, _}, _changeset),
    do: {:error, :not_found}

  defp handle_transaction_result({:error, :node, %Postgrex.Error{} = error, _changes}, changeset) do
    if FolderCycle.postgres_cycle_error?(error) do
      {:error, FolderCycle.add_changeset_error(changeset)}
    else
      {:error, error}
    end
  end

  defp handle_transaction_result({:error, _operation, %Ecto.Changeset{} = changeset, _changes}, _changeset) do
    {:error, changeset}
  end

  defp handle_transaction_result(error, _changeset), do: error
end
