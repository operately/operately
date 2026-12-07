defimpl OperatelyWeb.Api.Serializable, for: Operately.Activities.Content.TaskSizeChange do
  def serialize(_content, level: :essential), do: %{}
end
