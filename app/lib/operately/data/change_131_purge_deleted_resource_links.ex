defmodule Operately.Data.Change131PurgeDeletedResourceLinks do
  import Ecto.Query
  alias Operately.Repo

  defmodule Link do
    use Operately.Schema

    schema "resource_links" do
      field :node_id, :binary_id
      field :name, :string
      field :deleted_at, :utc_datetime_usec
    end
  end

  defmodule Activity do
    use Operately.Schema

    schema "activities" do
      field :action, :string
      field :content, :map
    end
  end

  def run do
    deleted =
      from l in Link,
        left_join: n in "resource_nodes", on: n.id == l.node_id,
        where: not is_nil(l.deleted_at) or not is_nil(n.deleted_at)

    links = Repo.all(deleted, with_deleted: true)
    names = Map.new(links, &{&1.id, &1.name})
    link_ids = Map.keys(names)
    node_ids = Enum.map(links, & &1.node_id) |> Enum.reject(&is_nil/1)

    # Keep the name in the feed after the link row is gone.
    from(a in Activity, where: a.action == "resource_hub_link_deleted" and a.content["link_id"] in ^link_ids)
    |> Repo.all()
    |> Enum.each(fn a ->
      content = Map.put(a.content, "link_name", Map.fetch!(names, a.content["link_id"]))
      Repo.update!(Ecto.Changeset.change(a, content: content))
    end)

    Repo.delete_all(from c in "comments", where: c.entity_type == "resource_hub_link" and type(c.entity_id, :binary_id) in ^link_ids)
    Repo.delete_all(from r in "reactions", where: r.entity_type == "resource_hub_link" and type(r.entity_id, :binary_id) in ^link_ids)
    Repo.delete_all(from e in "search_entries", where: e.source_type == "resource_hub_link" and type(e.source_id, :binary_id) in ^link_ids)
    Repo.delete_all(from(l in Link, where: l.id in ^link_ids), with_deleted: true)
    Repo.delete_all(from l in "subscription_lists", where: l.parent_type == "resource_hub_link" and type(l.parent_id, :binary_id) in ^link_ids)
    Repo.delete_all(from n in "resource_nodes", where: n.type == "link" and (type(n.id, :binary_id) in ^node_ids or not is_nil(n.deleted_at)))
  end
end
