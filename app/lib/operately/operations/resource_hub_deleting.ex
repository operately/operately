defmodule Operately.Operations.ResourceHubDeleting do
  import Ecto.Query, only: [from: 2]

  alias Ecto.Multi
  alias Operately.{Activities, Repo}
  alias Operately.Groups.Group
  alias Operately.Repo.Locking
  alias Operately.ResourceHubs.Node
  alias Operately.Search.Entry

  def run(author, hub) do
    Multi.new()
    |> Multi.run(:space, fn repo, _ -> Locking.lock_for_update(repo, %Group{id: hub.space_id}) end)
    |> Multi.run(:hub, fn repo, _ -> Locking.lock_for_update(repo, hub) end)
    |> Multi.run(:not_default, fn _, %{space: space, hub: current} ->
      if space.default_resource_hub_id == current.id, do: {:error, :default_hub}, else: {:ok, :allowed}
    end)
    |> Multi.run(:empty, fn repo, %{hub: current} -> ensure_empty(repo, current) end)
    |> Multi.delete_all(:search_entries, fn %{hub: current} -> from e in Entry, where: e.resource_hub_id == ^current.id end)
    |> Activities.insert_sync(author.id, :resource_hub_deleted, fn %{space: space, hub: current} ->
      %{company_id: space.company_id, space_id: space.id, resource_hub_id: current.id, name: current.name}
    end)
    |> Multi.delete(:deleted_hub, fn %{hub: current} -> current end)
    |> Repo.transaction()
    |> normalize_result()
  end

  defp ensure_empty(repo, hub) do
    if repo.exists?(from n in Node, where: n.resource_hub_id == ^hub.id) do
      {:error, :not_empty}
    else
      {:ok, :empty}
    end
  end

  defp normalize_result({:ok, %{deleted_hub: hub}}), do: {:ok, hub}
  defp normalize_result({:error, _step, error, _changes}), do: {:error, error}
end
