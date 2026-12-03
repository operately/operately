defmodule Operately.Data.Change128PurgeDeletedGoals do
  import Ecto.Query
  alias Operately.Repo

  defmodule Goal do
    use Operately.Schema

    schema "goals" do
      field :deleted_at, :utc_datetime_usec
    end
  end

  def run do
    from(g in Goal, where: not is_nil(g.deleted_at), select: g.id)
    |> Repo.all()
    |> Enum.each(&purge_goal/1)
  end

  defp purge_goal(goal_id) do
    hub_ids = child_ids("resource_hubs", :goal_id, [goal_id])
    node_ids = child_ids("resource_nodes", :resource_hub_id, hub_ids)
    document_ids = child_ids("resource_documents", :node_id, node_ids)
    activities = goal_activities(goal_id)
    thread_ids = Repo.all(from a in activities, where: not is_nil(a.comment_thread_id), select: type(a.comment_thread_id, :binary_id))

    owners = [
      {"goal_update", child_ids("goal_updates", :goal_id, [goal_id])},
      {"message", child_ids("messages", :goal_id, [goal_id])},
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

    # Projects own their search entries even when those entries also reference the goal.
    goal_entries = from e in "search_entries", where: type(e.goal_id, :binary_id) == ^goal_id
    Repo.update_all(from(e in goal_entries, where: not is_nil(e.project_id)), set: [goal_id: nil])
    Repo.delete_all(from e in goal_entries, or_where: type(e.resource_hub_id, :binary_id) in ^hub_ids)

    # The foreign keys clear subgoal and KPI links when the goal is deleted.
    Repo.update_all(from(p in "projects", where: type(p.goal_id, :binary_id) == ^goal_id), set: [goal_id: nil])
    Repo.delete_all(from(g in Goal, where: g.id == ^goal_id), with_deleted: true)
    Repo.delete_all(owned_rows("subscription_lists", :parent_type, :parent_id, owners))
  end

  defp goal_activities(goal_id) do
    contexts = from c in "access_contexts", where: type(c.goal_id, :binary_id) == ^goal_id, select: c.id

    # These two legacy events require the goal to render in a surviving space or project.
    from a in "activities",
      where: a.access_context_id in subquery(contexts),
      or_where: a.action in ["goal_archived", "project_goal_disconnection"] and a.content["goal_id"] == ^goal_id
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
