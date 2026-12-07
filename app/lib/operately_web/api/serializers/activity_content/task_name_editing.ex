defimpl OperatelyWeb.Api.Serializable, for: Operately.Activities.Content.TaskNameEditing do
  def serialize(_content, level: :essential), do: %{}
end
