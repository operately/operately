defmodule Operately.Operations.ResourceHubFileDeleting do
  import Ecto.Query
  alias Ecto.Multi
  alias Operately.Repo
  alias Operately.Activities
  alias Operately.Notifications.SubscriptionList
  alias Operately.ResourceHubs.{Parent, ResourceHub}
  alias Operately.Updates.{Comment, Reaction}
  alias Operately.Search.ResourceHubIndex

  def run(author, file) do
    Multi.new()
    |> Multi.run(:hub, fn repo, _ -> lock_hub(repo, file.resource_hub.id) end)
    |> Multi.run(:current, fn repo, _ -> Repo.Locking.lock_for_update(repo, file) end)
    |> Activities.insert_sync(author.id, :resource_hub_file_deleted, fn %{current: file} ->
      %{
        resource_hub_id: file.resource_hub.id,
        node_id: file.node_id,
        file_id: file.id,
        file_name: file.name,
      }
      |> Map.merge(Parent.parent_fields(file.resource_hub))
    end, include_notification: false)
    |> Multi.delete_all(:comments, from(c in Comment, where: c.entity_type == :resource_hub_file and c.entity_id == ^file.id))
    |> Multi.delete_all(:reactions, from(r in Reaction, where: r.entity_type == :resource_hub_file and r.entity_id == ^file.id))
    |> Multi.delete(:file, fn %{current: current} -> current end)
    |> Multi.delete(:node, file.node)
    |> Multi.delete_all(:subscription_lists, from(l in SubscriptionList, where: l.parent_type == :resource_hub_file and l.parent_id == ^file.id))
    |> ResourceHubIndex.delete_resource(:search_file, :file, file.id)
    |> Repo.transaction()
    |> OperatelyWeb.Api.Subscriptions.ProjectUpdated.broadcast_result(file.resource_hub.project_id)
    |> case do
      {:error, step, :not_found, _} when step in [:hub, :current] -> {:error, :not_found}
      result -> Repo.extract_result(result, :file)
    end
  end

  defp lock_hub(repo, hub_id) do
    # Serialize with hub deletion while allowing search workers to read the hub.
    query = from(h in ResourceHub, where: h.id == ^hub_id, select: h.id, lock: "FOR KEY SHARE")

    case repo.one(query) do
      nil -> {:error, :not_found}
      id -> {:ok, id}
    end
  end
end
