defmodule Operately.Operations.ResourceHubDocumentDeleting do
  import Ecto.Query
  alias Ecto.Multi
  alias Operately.{Activities, Repo}
  alias Operately.Comments.InlineThread
  alias Operately.Notifications.SubscriptionList
  alias Operately.Repo.Locking
  alias Operately.Search.ResourceHubIndex
  alias Operately.Updates.{Comment, Reaction}

  def run(_author, document) do
    Multi.new()
    |> Multi.run(:hub, fn repo, _ -> Locking.lock_resource_hub(repo, document.resource_hub.id) end)
    |> Multi.run(:current, fn repo, _ -> Locking.lock_for_update(repo, document) end)
    |> Multi.delete_all(:comments, comments(document.id))
    |> Multi.delete_all(:reactions, from(r in Reaction, where: r.entity_type == :resource_hub_document and r.entity_id == ^document.id))
    |> Multi.delete(:document, fn %{current: current} -> current end)
    |> Multi.delete(:node, document.node)
    |> Multi.run(:activities, fn _, %{node: node} -> {:ok, Activities.delete_for_resource_nodes([node.id])} end)
    |> Multi.delete_all(:subscription_lists, from(l in SubscriptionList, where: l.parent_type == :resource_hub_document and l.parent_id == ^document.id))
    |> ResourceHubIndex.delete_resource(:search_document, :document, document.id)
    |> Repo.transaction()
    |> OperatelyWeb.Api.Subscriptions.ProjectUpdated.broadcast_result(document.resource_hub.project_id)
    |> case do
      {:error, step, :not_found, _} when step in [:hub, :current] -> {:error, :not_found}
      result -> Repo.extract_result(result, :document)
    end
  end

  defp comments(document_id) do
    threads = from(t in InlineThread, where: t.resource_id == ^document_id, select: t.id)

    from(c in Comment,
      where:
        (c.entity_type == :resource_hub_document and c.entity_id == ^document_id) or
          (c.entity_type == :inline_thread and c.entity_id in subquery(threads))
    )
  end
end
