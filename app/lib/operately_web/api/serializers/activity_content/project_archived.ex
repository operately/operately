defimpl OperatelyWeb.Api.Serializable, for: Operately.Activities.Content.ProjectArchived do
  alias OperatelyWeb.Api.Serializer

  def serialize(content, level: :essential) do
    %{
      project: Serializer.serialize(content["project"], level: :essential)
    }
  end
end
