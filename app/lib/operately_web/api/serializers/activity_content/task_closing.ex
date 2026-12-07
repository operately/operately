defimpl OperatelyWeb.Api.Serializable, for: Operately.Activities.Content.TaskClosing do
  def serialize(_content, level: :essential), do: %{}
end
