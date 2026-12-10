defmodule Operately.Operations.ResourceHubLinkDeleting do
  import Ecto.Query
  alias Ecto.Multi
  alias Operately.Repo
  alias Operately.Activities
  alias Operately.Notifications.SubscriptionList
  alias Operately.Repo.Locking
  alias Operately.Updates.{Comment, Reaction}
  alias Operately.Search.ResourceHubIndex

  def run(_author, link) do
    Multi.new()
    |> Multi.run(:hub, fn repo, _ -> Locking.lock_resource_hub(repo, link.resource_hub.id) end)
    |> Multi.run(:current, fn repo, _ -> Locking.lock_for_update(repo, link) end)
    |> Multi.delete_all(:comments, from(c in Comment, where: c.entity_type == :resource_hub_link and c.entity_id == ^link.id))
    |> Multi.delete_all(:reactions, from(r in Reaction, where: r.entity_type == :resource_hub_link and r.entity_id == ^link.id))
    |> Multi.delete(:link, fn %{current: current} -> current end)
    |> Multi.delete(:node, link.node)
    |> Multi.run(:activities, fn _, %{node: node} -> {:ok, Activities.delete_for_resource_nodes([node.id])} end)
    |> Multi.delete_all(:subscription_lists, from(l in SubscriptionList, where: l.parent_type == :resource_hub_link and l.parent_id == ^link.id))
    |> ResourceHubIndex.delete_resource(:search_link, :link, link.id)
    |> Repo.transaction()
    |> OperatelyWeb.Api.Subscriptions.ProjectUpdated.broadcast_result(link.resource_hub.project_id)
    |> case do
      {:error, step, :not_found, _} when step in [:hub, :current] -> {:error, :not_found}
      result -> Repo.extract_result(result, :link)
    end
  end
end
