defimpl OperatelyWeb.Api.Serializable, for: Operately.Activities.Content.CompanyInvitationTokenCreated do
  def serialize(_content, level: :essential), do: %{}
end
