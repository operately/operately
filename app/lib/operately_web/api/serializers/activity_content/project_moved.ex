defimpl OperatelyWeb.Api.Serializable, for: Operately.Activities.Content.ProjectMoved do
  alias OperatelyWeb.Api.Serializer

  def serialize(content, level: :essential) do
    %{
      project: Serializer.serialize(content["project"], level: :essential),
      old_space: Serializer.serialize(content["old_space"]),
      new_space: Serializer.serialize(content["new_space"])
    }
  end
end
