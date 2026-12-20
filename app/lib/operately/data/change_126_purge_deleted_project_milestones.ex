defmodule Operately.Data.Change126PurgeDeletedProjectMilestones do
  import Ecto.Query
  alias Operately.Repo

  defmodule Milestone do
    use Operately.Schema

    schema "project_milestones" do
      field :project_id, :binary_id
      field :deleted_at, :utc_datetime_usec
    end
  end

  defmodule Project do
    use Operately.Schema

    schema "projects" do
      field :milestones_ordering_state, {:array, :string}
    end
  end

  defmodule Board do
    use Operately.Schema

    schema "task_boards" do
      field :project_id, :binary_id
      field :tasks_kanban_state, :map
    end
  end

  def run do
    deleted_milestones = Repo.all(from m in Milestone, where: not is_nil(m.deleted_at), select: [:project_id, :id])
    task_ids_by_milestone = deleted_milestones |> Enum.map(& &1.id) |> lock_task_ids_by_milestone()

    deleted_milestones
    |> Enum.group_by(& &1.project_id, & &1.id)
    |> Enum.each(fn {project_id, milestone_ids} ->
      task_ids = Enum.flat_map(milestone_ids, &Map.get(task_ids_by_milestone, &1, []))

      remove_ordering_paths(project_id, milestone_ids, task_ids)
      purge(milestone_ids, task_ids)
    end)
  end

  defp lock_task_ids_by_milestone([]), do: %{}

  defp lock_task_ids_by_milestone(milestone_ids) do
    from(t in "tasks",
      where: type(t.milestone_id, :binary_id) in ^milestone_ids,
      select: {type(t.milestone_id, :binary_id), type(t.id, :binary_id)},
      lock: "FOR UPDATE"
    )
    |> Repo.all()
    |> Enum.group_by(&elem(&1, 0), &elem(&1, 1))
  end

  defp purge(milestone_ids, task_ids) do
    linked_comments = from mc in "milestone_comments", where: type(mc.milestone_id, :binary_id) in ^milestone_ids, select: mc.comment_id

    comments =
      from c in owned_entities("comments", milestone_ids, task_ids),
        or_where: c.id in subquery(linked_comments),
        select: type(c.id, :binary_id)

    {_, comment_ids} = Repo.delete_all(comments)

    from(r in owned_entities("reactions", milestone_ids, task_ids), or_where: r.entity_type == "comment" and type(r.entity_id, :binary_id) in ^comment_ids)
    |> Repo.delete_all()

    from(e in "search_entries",
      where: e.source_type == "milestone" and type(e.source_id, :binary_id) in ^milestone_ids,
      or_where: e.source_type == "task" and type(e.source_id, :binary_id) in ^task_ids
    )
    |> Repo.delete_all()

    # Foreign keys cascade to tasks and their assignees.
    from(m in Milestone, where: m.id in ^milestone_ids)
    |> Repo.delete_all(with_deleted: true)

    from(l in "subscription_lists",
      where: l.parent_type == "project_milestone" and type(l.parent_id, :binary_id) in ^milestone_ids,
      or_where: l.parent_type == "project_task" and type(l.parent_id, :binary_id) in ^task_ids
    )
    |> Repo.delete_all()
  end

  defp owned_entities(table, milestone_ids, task_ids) do
    from r in table,
      where: r.entity_type == "project_milestone" and type(r.entity_id, :binary_id) in ^milestone_ids,
      or_where: r.entity_type == "project_task" and type(r.entity_id, :binary_id) in ^task_ids
  end

  defp remove_ordering_paths(nil, _milestone_ids, _task_ids), do: :ok

  defp remove_ordering_paths(project_id, milestone_ids, task_ids) do
    project = Repo.one!(from p in Project, where: p.id == ^project_id, lock: "FOR UPDATE")
    milestones = MapSet.new(milestone_ids, &Operately.ShortUuid.encode!/1)
    ordering = remove_paths(project.milestones_ordering_state, milestones)
    project |> Ecto.Changeset.change(milestones_ordering_state: ordering) |> Repo.update!()

    tasks = MapSet.new(task_ids, &Operately.ShortUuid.encode!/1)

    for board <- Repo.all(from b in Board, where: b.project_id == ^project_id and not is_nil(b.tasks_kanban_state), lock: "FOR UPDATE") do
      lanes = Map.new(board.tasks_kanban_state, fn {lane, paths} -> {lane, remove_paths(paths, tasks)} end)
      board |> Ecto.Changeset.change(tasks_kanban_state: lanes) |> Repo.update!()
    end
  end

  defp remove_paths(paths, removed) when is_list(paths) do
    Enum.reject(paths, fn path -> is_binary(path) and MapSet.member?(removed, path |> String.split("-") |> List.last()) end)
  end

  defp remove_paths(value, _removed), do: value
end
