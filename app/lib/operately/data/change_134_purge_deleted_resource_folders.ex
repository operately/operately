defmodule Operately.Data.Change134PurgeDeletedResourceFolders do
  import Ecto.Query

  alias Operately.Repo

  def run do
    folders = deleted_folders()
    folder_ids = Enum.map(folders, & &1.id)
    folder_node_ids = folders |> Enum.map(& &1.node_id) |> Enum.reject(&is_nil/1)
    node_ids = deleted_node_ids(folder_ids, folder_node_ids)
    document_ids = child_ids("resource_documents", :node_id, node_ids)
    file_ids = child_ids("resource_files", :node_id, node_ids)
    link_ids = child_ids("resource_links", :node_id, node_ids)
    thread_ids = child_ids("inline_threads", :resource_id, document_ids)
    resource_ids = document_ids ++ file_ids ++ link_ids
    entity_ids = resource_ids ++ thread_ids
    search_source_ids = folder_ids ++ resource_ids

    preserve_folder_names(folder_ids)
    Repo.delete_all(from c in "comments", where: type(c.entity_id, :binary_id) in ^entity_ids)
    Repo.delete_all(from r in "reactions", where: type(r.entity_id, :binary_id) in ^entity_ids)

    Repo.delete_all(
      from e in "search_entries", where: e.source_type in ~w(resource_hub_folder resource_hub_document resource_hub_file resource_hub_link) and type(e.source_id, :binary_id) in ^search_source_ids
    )

    Repo.delete_all(from n in "resource_nodes", where: type(n.id, :binary_id) in ^node_ids)
    Repo.delete_all(from f in "resource_folders", where: type(f.id, :binary_id) in ^folder_ids)
    Repo.delete_all(from l in "subscription_lists", where: l.parent_type in ~w(resource_hub_document resource_hub_file resource_hub_link) and type(l.parent_id, :binary_id) in ^resource_ids)
  end

  defp deleted_folders do
    roots =
      from f in "resource_folders", left_join: n in "resource_nodes", on: n.id == f.node_id, where: not is_nil(f.deleted_at) or not is_nil(n.deleted_at), select: %{id: f.id, node_id: f.node_id}

    children =
      from parent in "deleted_folders", join: n in "resource_nodes", on: n.parent_folder_id == parent.id, join: f in "resource_folders", on: f.node_id == n.id, select: %{id: f.id, node_id: f.node_id}

    tree = union(roots, ^children)

    from(f in "deleted_folders", select: %{id: type(f.id, :binary_id), node_id: type(f.node_id, :binary_id)})
    |> recursive_ctes(true)
    |> with_cte("deleted_folders", as: ^tree)
    |> Repo.all()
  end

  defp deleted_node_ids(folder_ids, folder_node_ids) do
    Repo.all(
      from n in "resource_nodes",
        where: not is_nil(n.deleted_at) or type(n.parent_folder_id, :binary_id) in ^folder_ids or type(n.id, :binary_id) in ^folder_node_ids,
        select: type(n.id, :binary_id)
    )
  end

  defp child_ids(table, foreign_key, ids) do
    Repo.all(from r in table, where: type(field(r, ^foreign_key), :binary_id) in ^ids, select: type(r.id, :binary_id))
  end

  defp preserve_folder_names(folder_ids) do
    from(a in "activities",
      join: f in "resource_folders",
      on: fragment("?::text = (? ->> 'folder_id')", f.id, a.content),
      where: a.action == "resource_hub_folder_deleted" and type(f.id, :binary_id) in ^folder_ids,
      where: is_nil(fragment("? ->> 'folder_name'", a.content)) and not is_nil(f.name),
      update: [set: [content: fragment("jsonb_set(?, '{folder_name}', to_jsonb(?))", a.content, f.name)]]
    )
    |> Repo.update_all([])
  end
end
