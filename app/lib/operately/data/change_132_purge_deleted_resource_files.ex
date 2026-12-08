defmodule Operately.Data.Change132PurgeDeletedResourceFiles do
  import Ecto.Query
  alias Operately.Repo

  defmodule File do
    use Operately.Schema

    schema "resource_files" do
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
      from f in File,
        left_join: n in "resource_nodes", on: n.id == f.node_id,
        where: not is_nil(f.deleted_at) or not is_nil(n.deleted_at)

    files = Repo.all(deleted, with_deleted: true)
    names = Map.new(files, &{&1.id, &1.name})
    file_ids = Map.keys(names)
    node_ids = Enum.map(files, & &1.node_id) |> Enum.reject(&is_nil/1)

    # Keep the name in the feed after the file row is gone.
    from(a in Activity, where: a.action == "resource_hub_file_deleted" and a.content["file_id"] in ^file_ids)
    |> Repo.all()
    |> Enum.each(fn a ->
      content = Map.put(a.content, "file_name", Map.fetch!(names, a.content["file_id"]))
      Repo.update!(Ecto.Changeset.change(a, content: content))
    end)

    Repo.delete_all(from c in "comments", where: c.entity_type == "resource_hub_file" and type(c.entity_id, :binary_id) in ^file_ids)
    Repo.delete_all(from r in "reactions", where: r.entity_type == "resource_hub_file" and type(r.entity_id, :binary_id) in ^file_ids)
    Repo.delete_all(from e in "search_entries", where: e.source_type == "resource_hub_file" and type(e.source_id, :binary_id) in ^file_ids)
    Repo.delete_all(from(f in File, where: f.id in ^file_ids), with_deleted: true)
    Repo.delete_all(from l in "subscription_lists", where: l.parent_type == "resource_hub_file" and type(l.parent_id, :binary_id) in ^file_ids)
    Repo.delete_all(from n in "resource_nodes", where: n.type == "file" and (type(n.id, :binary_id) in ^node_ids or not is_nil(n.deleted_at)))
  end
end
