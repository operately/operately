defmodule Operately.Data.Change129PurgeDeletedSpaces do
  import Ecto.Query
  alias Operately.Data.{Change127PurgeDeletedProjects, Change128PurgeDeletedGoals}
  alias Operately.Repo

  defmodule Space do
    use Operately.Schema

    schema "groups" do
      field :deleted_at, :utc_datetime_usec
    end
  end

  def run do
    from(s in Space, where: not is_nil(s.deleted_at), select: s.id)
    |> Repo.all()
    |> Enum.each(&purge_space/1)
  end

  defp purge_space(space_id) do
    # Purging goals also detaches projects and subgoals in surviving spaces.
    child_ids("projects", :group_id, [space_id]) |> Enum.each(&Change127PurgeDeletedProjects.purge_project/1)
    child_ids("goals", :group_id, [space_id]) |> Enum.each(&Change128PurgeDeletedGoals.purge_goal/1)

    task_ids = child_ids("tasks", :space_id, [space_id])
    kpi_ids = child_ids("kpis", :space_id, [space_id])
    board_ids = child_ids("messages_boards", :space_id, [space_id])
    hub_ids = child_ids("resource_hubs", :space_id, [space_id])
    node_ids = child_ids("resource_nodes", :resource_hub_id, hub_ids)
    document_ids = child_ids("resource_documents", :node_id, node_ids)
    activities = space_activities(space_id)
    thread_ids = Repo.all(from a in activities, where: not is_nil(a.comment_thread_id), select: type(a.comment_thread_id, :binary_id))

    owners = [
      {"space_task", task_ids},
      # Tasks moved into the space can still have project-task comments and subscriptions.
      {"project_task", task_ids},
      {"kpi", kpi_ids},
      {"kpi_entry", child_ids("kpi_entries", :kpi_id, kpi_ids)},
      {"message", child_ids("messages", :messages_board_id, board_ids)},
      {"comment_thread", thread_ids},
      {"resource_hub_document", document_ids},
      {"inline_thread", child_ids("inline_threads", :resource_id, document_ids)},
      {"resource_hub_file", child_ids("resource_files", :node_id, node_ids)},
      {"resource_hub_link", child_ids("resource_links", :node_id, node_ids)}
    ]

    comments = from c in owned_rows("comments", :entity_type, :entity_id, owners), select: type(c.id, :binary_id)
    {_, comment_ids} = Repo.delete_all(comments)
    Repo.delete_all(owned_rows("reactions", :entity_type, :entity_id, [{"comment", comment_ids} | owners]))
    Repo.delete_all(activities)
    Repo.delete_all(from t in "comment_threads", where: type(t.id, :binary_id) in ^thread_ids)

    from(e in "search_entries",
      where: type(e.space_id, :binary_id) == ^space_id or type(e.resource_hub_id, :binary_id) in ^hub_ids,
      or_where: e.source_type == "task" and type(e.source_id, :binary_id) in ^task_ids
    )
    |> Repo.delete_all()

    Repo.delete_all(from(s in Space, where: s.id == ^space_id), with_deleted: true)
    Repo.delete_all(owned_rows("subscription_lists", :parent_type, :parent_id, owners))
  end

  defp space_activities(space_id) do
    contexts = from c in "access_contexts", where: type(c.group_id, :binary_id) == ^space_id, select: c.id

    # Move events in surviving contexts need both spaces to render.
    from a in "activities",
      where: a.access_context_id in subquery(contexts),
      or_where: a.action == "project_moved" and (a.content["old_space_id"] == ^space_id or a.content["new_space_id"] == ^space_id),
      or_where: a.action == "goal_space_updating" and (a.content["old_space_id"] == ^space_id or a.content["space_id"] == ^space_id)
  end

  defp child_ids(table, foreign_key, parent_ids) do
    Repo.all(from row in table, where: type(field(row, ^foreign_key), :binary_id) in ^parent_ids, select: type(row.id, :binary_id))
  end

  defp owned_rows(table, type_field, id_field, owners) do
    Enum.reduce(owners, from(r in table, where: false), fn {kind, ids}, query ->
      from r in query, or_where: field(r, ^type_field) == ^kind and type(field(r, ^id_field), :binary_id) in ^ids
    end)
  end
end
