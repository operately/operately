defimpl OperatelyWeb.Api.Serializable, for: Operately.WorkMaps.WorkMapItem do
  alias Operately.Projects.OrderingState
  alias Operately.WorkMaps.WorkMapMilestone
  alias OperatelyWeb.Api.Serializer
  alias OperatelyWeb.Paths

  def serialize(item, level: :essential) do
    %{
      id: item_id(item),
      parent_id: item.parent_id,
      name: item.name,
      status: item.status,
      task_status: OperatelyWeb.Api.Serializer.serialize(item.task_status),
      state: item.state,
      progress: item.progress,
      task_completion: item.task_completion,
      type: item.type,
      item_path: item_path(item),
      space: OperatelyWeb.Api.Serializer.serialize(item.space),
      space_path: space_path(item),
      project: item.project && OperatelyWeb.Api.Serializer.serialize(item.project),
      project_path: item.project && Paths.project_path(item.company, item.project),
      owner: OperatelyWeb.Api.Serializer.serialize(item.owner),
      owner_path: item.owner && Paths.person_path(item.company, item.owner),
      reviewer: OperatelyWeb.Api.Serializer.serialize(item.reviewer),
      reviewer_path: reviewer_path(item),
      next_step: item.next_step,
      is_new: item.is_new,
      inserted_at: Serializer.serialize(item.resource.inserted_at),
      completed_on: OperatelyWeb.Api.Serializer.serialize(item.completed_on),
      last_check_in_at: Serializer.serialize(item.last_check_in_at),
      timeframe: OperatelyWeb.Api.Serializer.serialize(item.timeframe),
      assigned_at: OperatelyWeb.Api.Serializer.serialize(item.assigned_at),
      milestones: serialize_milestones(item),
      targets: serialize_targets(item),
      checklist: serialize_checklist(item),
      children: OperatelyWeb.Api.Serializer.serialize(item.children),
      privacy: OperatelyWeb.Api.Serializer.serialize(item.privacy),
      assignees: OperatelyWeb.Api.Serializer.serialize(item.assignees)
    }
    |> Map.merge(serialize_task_fields(item))
  end

  defp serialize_task_fields(%{type: :task, resource: task}) do
    %{
      task_statuses: Serializer.serialize(task.available_statuses),
      can_edit_task: task.permissions && task.permissions.can_edit
    }
  end

  defp serialize_task_fields(_item), do: %{}

  defp serialize_milestones(%{state: :closed}), do: []

  defp serialize_milestones(%{type: :project, resource: project = %{milestones: milestones}}) when is_list(milestones) do
    project.milestones_ordering_state
    |> OrderingState.ordered(milestones)
    |> Enum.map(&WorkMapMilestone.from_milestone/1)
    |> Serializer.serialize()
  end

  defp serialize_milestones(_item), do: []

  defp serialize_targets(%{state: :closed}), do: []

  defp serialize_targets(%{type: :goal, resource: %{targets: targets}}) when is_list(targets) do
    OperatelyWeb.Api.Serializer.serialize(targets)
  end

  defp serialize_targets(_item), do: []

  defp serialize_checklist(%{state: :closed}), do: []

  defp serialize_checklist(%{type: :goal, resource: %{checks: checks}}) when is_list(checks) do
    OperatelyWeb.Api.Serializer.serialize(checks)
  end

  defp serialize_checklist(_item), do: []

  defp item_id(item) do
    case item.type do
      :goal -> Paths.goal_id(item.resource)
      :project -> Paths.project_id(item.resource)
      :task -> Paths.task_id(item.resource)
    end
  end

  defp item_path(item) do
    cond do
      item.type == :goal -> Paths.goal_path(item.company, item.resource)
      item.type == :project -> Paths.project_path(item.company, item.resource)
      item.type == :task and not is_nil(item.resource.project_id) -> Paths.project_task_path(item.company, item.resource)
      item.type == :task -> Paths.space_task_path(item.company, item.space, item.resource)
    end
  end

  defp reviewer_path(item) do
    if item.reviewer && Ecto.assoc_loaded?(item.reviewer) do
      Paths.person_path(item.company, item.reviewer)
    else
      nil
    end
  end

  defp space_path(item) do
    case item.space do
      %Operately.Groups.Group{} -> Paths.space_work_map_path(item.company, item.space)
      _ -> nil
    end
  end
end
