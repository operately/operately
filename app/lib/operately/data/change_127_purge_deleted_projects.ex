defmodule Operately.Data.Change127PurgeDeletedProjects do
  import Ecto.Query
  alias Operately.Repo

  defmodule Project do
    use Operately.Schema

    schema "projects" do
      field :deleted_at, :utc_datetime_usec
    end
  end

  def run do
    from(p in Project, where: not is_nil(p.deleted_at), select: p.id)
    |> Repo.all()
    |> Enum.each(&purge_project/1)
  end

  defp purge_project(project_id) do
    milestone_ids = child_ids("project_milestones", :project_id, [project_id])

    task_ids =
      Repo.all(
        from t in "tasks",
          where: type(t.project_id, :binary_id) == ^project_id or type(t.milestone_id, :binary_id) in ^milestone_ids,
          select: type(t.id, :binary_id)
      )

    hub_ids = child_ids("resource_hubs", :project_id, [project_id])
    node_ids = child_ids("resource_nodes", :resource_hub_id, hub_ids)
    document_ids = child_ids("resource_documents", :node_id, node_ids)
    thread_ids = comment_thread_ids(project_id)

    # Capture polymorphic owners before the project foreign keys cascade.
    owners = [
      {"project", [project_id]},
      {"project_milestone", milestone_ids},
      {"project_task", task_ids},
      # Tasks moved from a space keep their earlier comment and subscription types.
      {"space_task", task_ids},
      {"project_check_in", child_ids("project_check_ins", :project_id, [project_id])},
      {"project_retrospective", child_ids("project_retrospectives", :project_id, [project_id])},
      {"message", child_ids("messages", :project_id, [project_id])},
      {"comment_thread", thread_ids},
      {"resource_hub_document", document_ids},
      {"inline_thread", child_ids("inline_threads", :resource_id, document_ids)},
      {"resource_hub_file", child_ids("resource_files", :node_id, node_ids)},
      {"resource_hub_link", child_ids("resource_links", :node_id, node_ids)}
    ]

    linked_comments = from mc in "milestone_comments", where: type(mc.milestone_id, :binary_id) in ^milestone_ids, select: mc.comment_id

    comments =
      from c in owned_rows("comments", :entity_type, :entity_id, owners),
        or_where: c.id in subquery(linked_comments),
        select: type(c.id, :binary_id)

    {_, comment_ids} = Repo.delete_all(comments)
    Repo.delete_all(owned_rows("reactions", :entity_type, :entity_id, [{"comment", comment_ids} | owners]))
    Repo.delete_all(from t in "comment_threads", where: type(t.id, :binary_id) in ^thread_ids)

    from(e in "search_entries",
      where: type(e.project_id, :binary_id) == ^project_id or type(e.resource_hub_id, :binary_id) in ^hub_ids,
      or_where: e.source_type == "milestone" and type(e.source_id, :binary_id) in ^milestone_ids,
      or_where: e.source_type == "task" and type(e.source_id, :binary_id) in ^task_ids
    )
    |> Repo.delete_all()

    from(p in Project, where: p.id == ^project_id) |> Repo.delete_all(with_deleted: true)
    Repo.delete_all(owned_rows("subscription_lists", :parent_type, :parent_id, owners))
  end

  defp child_ids(table, foreign_key, parent_ids) do
    Repo.all(from row in table, where: type(field(row, ^foreign_key), :binary_id) in ^parent_ids, select: type(row.id, :binary_id))
  end

  defp comment_thread_ids(project_id) do
    activity_threads =
      from a in "activities", join: context in "access_contexts", on: context.id == a.access_context_id, where: type(context.project_id, :binary_id) == ^project_id, select: a.comment_thread_id

    Repo.all(
      from t in "comment_threads",
        where: t.parent_type == "project" and type(t.parent_id, :binary_id) == ^project_id,
        or_where: t.id in subquery(activity_threads),
        select: type(t.id, :binary_id)
    )
  end

  defp owned_rows(table, type_field, id_field, owners) do
    Enum.reduce(owners, from(r in table, where: false), fn {kind, ids}, query ->
      from r in query, or_where: field(r, ^type_field) == ^kind and type(field(r, ^id_field), :binary_id) in ^ids
    end)
  end
end
