defimpl OperatelyWeb.Api.Serializable, for: Operately.Activities.Content.TaskStatusChange do
  def serialize(_content, level: :essential), do: %{}
end
