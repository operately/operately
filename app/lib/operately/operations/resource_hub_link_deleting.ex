defmodule Operately.Operations.ResourceHubLinkDeleting do
  import Ecto.Query
  alias Ecto.Multi
  alias Operately.Repo
  alias Operately.Activities
  alias Operately.Notifications.SubscriptionList
  alias Operately.Repo.Locking
  alias Operately.ResourceHubs.Parent
  alias Operately.Updates.{Comment, Reaction}
  alias Operately.Search.ResourceHubIndex

  def run(author, link) do
    Multi.new()
    |> Multi.run(:hub, fn repo, _ -> Locking.lock_resource_hub(repo, link.resource_hub.id) end)
    |> Multi.run(:current, fn repo, _ -> Locking.lock_for_update(repo, link) end)
    |> Activities.insert_sync(author.id, :resource_hub_link_deleted, fn %{current: link} ->
      %{
        resource_hub_id: link.resource_hub.id,
        node_id: link.node_id,
        link_id: link.id,
        link_name: link.name,
      }
      |> Map.merge(Parent.parent_fields(link.resource_hub))
    end, include_notification: false)
    |> Multi.delete_all(:comments, from(c in Comment, where: c.entity_type == :resource_hub_link and c.entity_id == ^link.id))
    |> Multi.delete_all(:reactions, from(r in Reaction, where: r.entity_type == :resource_hub_link and r.entity_id == ^link.id))
    |> Multi.delete(:link, fn %{current: current} -> current end)
    |> Multi.delete(:node, link.node)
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
