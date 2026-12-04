defimpl OperatelyWeb.Api.Serializable, for: Operately.Activities.Content.TaskPriorityChange do
  def serialize(_content, level: :essential), do: %{}
end
