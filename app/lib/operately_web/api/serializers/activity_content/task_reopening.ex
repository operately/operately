defimpl OperatelyWeb.Api.Serializable, for: Operately.Activities.Content.TaskReopening do
  def serialize(_content, level: :essential), do: %{}
end
