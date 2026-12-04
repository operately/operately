defimpl OperatelyWeb.Api.Serializable, for: Operately.Activities.Content.TaskAssigneeAssignment do
  def serialize(_content, level: :essential), do: %{}
end
