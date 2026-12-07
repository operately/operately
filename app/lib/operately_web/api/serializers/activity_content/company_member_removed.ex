defimpl OperatelyWeb.Api.Serializable, for: Operately.Activities.Content.CompanyMemberRemoved do
  def serialize(_content, level: :essential), do: %{}
end
