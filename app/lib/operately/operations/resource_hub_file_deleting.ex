defmodule Operately.Operations.ResourceHubFileDeleting do
  import Ecto.Query
  alias Ecto.Multi
  alias Operately.Repo
  alias Operately.Activities
  alias Operately.Notifications.SubscriptionList
  alias Operately.Repo.Locking
  alias Operately.Updates.{Comment, Reaction}
  alias Operately.Search.ResourceHubIndex

  def run(_author, file) do
    Multi.new()
    |> Multi.run(:hub, fn repo, _ -> Locking.lock_resource_hub(repo, file.resource_hub.id) end)
    |> Multi.run(:current, fn repo, _ -> Locking.lock_for_update(repo, file) end)
    |> Multi.delete_all(:comments, from(c in Comment, where: c.entity_type == :resource_hub_file and c.entity_id == ^file.id))
    |> Multi.delete_all(:reactions, from(r in Reaction, where: r.entity_type == :resource_hub_file and r.entity_id == ^file.id))
    |> Multi.delete(:file, fn %{current: current} -> current end)
    |> Multi.delete(:node, file.node)
    |> Multi.run(:activities, fn _, %{node: node} -> {:ok, Activities.delete_for_resource_nodes([node.id])} end)
    |> Multi.delete_all(:subscription_lists, from(l in SubscriptionList, where: l.parent_type == :resource_hub_file and l.parent_id == ^file.id))
    |> ResourceHubIndex.delete_resource(:search_file, :file, file.id)
    |> Repo.transaction()
    |> OperatelyWeb.Api.Subscriptions.ProjectUpdated.broadcast_result(file.resource_hub.project_id)
    |> case do
      {:error, step, :not_found, _} when step in [:hub, :current] -> {:error, :not_found}
      result -> Repo.extract_result(result, :file)
    end
  end
end
