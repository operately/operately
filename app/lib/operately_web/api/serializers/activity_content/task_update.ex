defimpl OperatelyWeb.Api.Serializable, for: Operately.Activities.Content.TaskUpdate do
  def serialize(_content, level: :essential), do: %{}
end
