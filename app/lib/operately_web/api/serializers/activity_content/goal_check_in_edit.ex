defimpl OperatelyWeb.Api.Serializable, for: Operately.Activities.Content.GoalCheckInEdit do
  def serialize(_content, level: :essential), do: %{}
end
