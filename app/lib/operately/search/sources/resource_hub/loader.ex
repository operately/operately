defmodule Operately.Search.Sources.ResourceHub.Loader do
  @moduledoc false

  import Ecto.Query

  alias Operately.Repo
  alias Operately.ResourceHubs.{Node, ResourceHub}
  alias Operately.Search.Source
  alias Operately.Search.Sources.ResourceHub.{AncestorVisibility, Metadata, Record}

  def fetch_batch(schema, cursor, limit), do: {:ok, load_batch(schema, cursor, limit)}

  def fetch_by_ids(_schema, []), do: {:ok, []}

  def fetch_by_ids(schema, ids) do
    query = from(resource in schema, where: resource.id in ^ids)
    {:ok, load_resources(schema, candidates(query))}
  end

  defp load_batch(schema, cursor, limit) do
    query = schema |> after_cursor(cursor) |> order_by([resource], asc: resource.id) |> limit(^limit)
    candidates = candidates(query)
    records = load_resources(schema, candidates)
    remaining = limit - length(records)

    # Fill gaps left by deletes while waiting for the hub locks so the scan continues.
    if remaining > 0 and length(candidates) == limit do
      records ++ load_batch(schema, List.last(candidates).id, remaining)
    else
      records
    end
  end

  defp candidates(query) do
    query |> select([resource], %{id: resource.id, node_id: resource.node_id}) |> Repo.all()
  end

  # Folder deletion locks the hub before cascading to any resource or node.
  defp lock_hubs(candidates) do
    node_ids = Enum.map(candidates, & &1.node_id) |> Enum.reject(&is_nil/1)
    hub_ids = from(n in Node, where: n.id in ^node_ids, select: n.resource_hub_id)

    from(h in ResourceHub, where: h.id in subquery(hub_ids), order_by: h.id)
    |> Source.lock_for_maintenance()
    |> Repo.all()
  end

  defp load_resources(_schema, []), do: []

  defp load_resources(schema, candidates) do
    hubs = lock_hubs(candidates)
    ids = Enum.map(candidates, & &1.id)

    schema
    |> where([resource], resource.id in ^ids)
    |> order_by([resource], asc: resource.id)
    |> Source.lock_for_maintenance()
    |> Repo.all()
    |> hydrate(hubs)
  end

  defp hydrate([], _hubs), do: []

  defp hydrate(resources, hubs) do
    nodes = load_nodes(resources)
    nodes_by_id = Map.new(nodes, &{&1.id, &1})
    metadata = Metadata.load(hubs)
    hidden_node_ids = AncestorVisibility.hidden_node_ids(nodes)

    Enum.map(resources, fn resource ->
      node = Map.get(nodes_by_id, resource.node_id)
      scope = node && Map.get(metadata, node.resource_hub_id)

      %Record{
        id: resource.id,
        resource: resource,
        node: node,
        company_id: scope && scope.company_id,
        access_context_id: scope && scope.access_context_id,
        resource_hub_id: scope && scope.resource_hub_id,
        space_id: scope && scope.space_id,
        project_id: scope && scope.project_id,
        goal_id: scope && scope.goal_id,
        scope_updated_at: scope && scope.scope_updated_at,
        owning_parent_deleted?: is_nil(scope) or scope.owning_parent_deleted?,
        hidden_by_invalid_folder?: node && MapSet.member?(hidden_node_ids, node.id)
      }
    end)
  end

  defp load_nodes(resources) do
    node_ids = Enum.map(resources, & &1.node_id)

    Node
    |> where([node], node.id in ^node_ids)
    |> Source.lock_for_maintenance()
    |> Repo.all()
  end

  defp after_cursor(query, nil), do: query
  defp after_cursor(query, cursor), do: where(query, [resource], resource.id > ^cursor)
end
