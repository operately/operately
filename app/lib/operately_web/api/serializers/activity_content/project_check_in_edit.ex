defimpl OperatelyWeb.Api.Serializable, for: Operately.Activities.Content.ProjectCheckInEdit do
  def serialize(_content, level: :essential), do: %{}
end
