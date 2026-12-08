defmodule Operately.Operations.ResourceHubDocumentDeleting do
  import Ecto.Query
  alias Ecto.Multi
  alias Operately.{Activities, Repo}
  alias Operately.Comments.InlineThread
  alias Operately.Notifications.SubscriptionList
  alias Operately.Repo.Locking
  alias Operately.ResourceHubs.Parent
  alias Operately.Search.ResourceHubIndex
  alias Operately.Updates.{Comment, Reaction}

  def run(author, document) do
    Multi.new()
    |> Multi.run(:hub, fn repo, _ -> Locking.lock_resource_hub(repo, document.resource_hub.id) end)
    |> Multi.run(:current, fn repo, _ -> Locking.lock_for_update(repo, document) end)
    |> Activities.insert_sync(author.id, :resource_hub_document_deleted, fn %{current: document} ->
      %{
        resource_hub_id: document.resource_hub.id,
        node_id: document.node_id,
        document_id: document.id,
        document_name: document.name,
      }
      |> Map.merge(Parent.parent_fields(document.resource_hub))
    end, include_notification: false)
    |> Multi.delete_all(:comments, comments(document.id))
    |> Multi.delete_all(:reactions, from(r in Reaction, where: r.entity_type == :resource_hub_document and r.entity_id == ^document.id))
    |> Multi.delete(:document, fn %{current: current} -> current end)
    |> Multi.delete(:node, document.node)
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
