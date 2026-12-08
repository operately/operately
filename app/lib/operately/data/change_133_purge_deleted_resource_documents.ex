defmodule Operately.Data.Change133PurgeDeletedResourceDocuments do
  import Ecto.Query
  alias Operately.Repo

  defmodule Document do
    use Operately.Schema

    schema "resource_documents" do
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
      from d in Document,
        left_join: n in "resource_nodes", on: n.id == d.node_id,
        where: not is_nil(d.deleted_at) or not is_nil(n.deleted_at)

    documents = Repo.all(deleted, with_deleted: true)
    names = Map.new(documents, &{&1.id, &1.name})
    document_ids = Map.keys(names)
    node_ids = Enum.map(documents, & &1.node_id) |> Enum.reject(&is_nil/1)

    preserve_deleted_document_names(names, document_ids)
    delete_comments(document_ids)
    Repo.delete_all(from r in "reactions", where: r.entity_type == "resource_hub_document" and type(r.entity_id, :binary_id) in ^document_ids)
    Repo.delete_all(from e in "search_entries", where: e.source_type == "resource_hub_document" and type(e.source_id, :binary_id) in ^document_ids)
    Repo.delete_all(from(d in Document, where: d.id in ^document_ids), with_deleted: true)
    Repo.delete_all(from l in "subscription_lists", where: l.parent_type == "resource_hub_document" and type(l.parent_id, :binary_id) in ^document_ids)
    Repo.delete_all(from n in "resource_nodes", where: n.type == "document" and (type(n.id, :binary_id) in ^node_ids or not is_nil(n.deleted_at)))
    backfill_document_comment_node_ids()
  end

  defp backfill_document_comment_node_ids do
    from(activity in Activity,
      join: document in Document,
      on: fragment("?::text = (? ->> 'document_id')", document.id, activity.content),
      where: activity.action == "resource_hub_document_commented",
      where: is_nil(fragment("? ->> 'node_id'", activity.content)) and not is_nil(document.node_id),
      update: [set: [content: fragment("jsonb_set(?, '{node_id}', to_jsonb(?))", activity.content, document.node_id)]]
    )
    |> Repo.update_all([])
  end

  defp preserve_deleted_document_names(names, document_ids) do
    from(a in Activity, where: a.action == "resource_hub_document_deleted" and a.content["document_id"] in ^document_ids)
    |> Repo.all()
    |> Enum.each(fn activity ->
      content = Map.put_new(activity.content, "document_name", Map.fetch!(names, activity.content["document_id"]))
      Repo.update!(Ecto.Changeset.change(activity, content: content))
    end)
  end

  defp delete_comments(document_ids) do
    threads = from t in "inline_threads", where: type(t.resource_id, :binary_id) in ^document_ids, select: type(t.id, :binary_id)

    Repo.delete_all(
      from c in "comments",
        where:
          (c.entity_type == "resource_hub_document" and type(c.entity_id, :binary_id) in ^document_ids) or
            (c.entity_type == "inline_thread" and type(c.entity_id, :binary_id) in subquery(threads))
    )
  end
end
