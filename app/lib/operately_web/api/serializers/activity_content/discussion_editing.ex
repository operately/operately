defimpl OperatelyWeb.Api.Serializable, for: Operately.Activities.Content.DiscussionEditing do
  def serialize(_content, level: :essential), do: %{}
end
