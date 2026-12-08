defmodule Operately.Operations.ResourceHubFolderDeleting do
  import Ecto.Query, only: [from: 2]

  alias Ecto.Multi
  alias Operately.{Activities, Repo, Updates}
  alias Operately.Comments.InlineThread
  alias Operately.Notifications.SubscriptionList
  alias Operately.Repo.Locking
  alias Operately.ResourceHubs.Document
  alias Operately.ResourceHubs.Parent
  alias Operately.Search.Indexer
  alias Operately.Search.ResourceHubIndex.Tree

  def run(author, folder) do
    Multi.new()
    # Node inserts take a foreign-key lock on the hub, and moves lock it explicitly.
    |> Multi.run(:hub, fn repo, _ -> Locking.lock_for_update(repo, folder.resource_hub) end)
    |> Multi.run(:folder, fn repo, _ -> Locking.lock_for_update(repo, folder) end)
    |> Multi.run(:tree, fn repo, _ -> load_tree(repo, folder.id) end)
    |> Activities.insert_sync(author.id, :resource_hub_folder_deleted, fn %{folder: folder} ->
      %{
        resource_hub_id: folder.resource_hub.id,
        node_id: folder.node_id,
        folder_id: folder.id,
        folder_name: folder.name,
      }
      |> Map.merge(Parent.parent_fields(folder.resource_hub))
    end, include_notification: false)
    |> Multi.delete(:node, fn %{folder: folder} -> folder.node end)
    |> Multi.run(:cleanup, fn repo, %{tree: tree} -> cleanup(repo, tree) end)
    |> Repo.transaction()
    |> OperatelyWeb.Api.Subscriptions.ProjectUpdated.broadcast_result(folder.resource_hub.project_id)
    |> case do
      {:error, step, :not_found, _} when step in [:hub, :folder] -> {:error, :not_found}
      result -> Repo.extract_result(result, :folder)
    end
  end

  defp load_tree(repo, folder_id) do
    manifest = Tree.manifest(folder_id)
    # Serialize with inline-thread writes before capturing the IDs that cascade away.
    document_ids = repo.all(from d in Document, where: d.id in ^manifest["resource_hub_document"], order_by: d.id, select: d.id, lock: "FOR UPDATE")
    thread_ids = repo.all(from t in InlineThread, where: t.resource_id in ^document_ids, select: t.id)
    resource_ids = Map.values(manifest) |> List.flatten()

    {:ok, %{resource_ids: resource_ids, thread_ids: thread_ids, search_keys: Tree.keys(manifest)}}
  end

  defp cleanup(repo, tree) do
    entity_ids = tree.resource_ids ++ tree.thread_ids
    Updates.delete_comments(entity_ids)
    Updates.delete_reactions(entity_ids)
    repo.delete_all(from l in SubscriptionList, where: l.parent_id in ^tree.resource_ids and l.parent_type in [:resource_hub_document, :resource_hub_file, :resource_hub_link])
    Indexer.delete_many(tree.search_keys)
  end
end
