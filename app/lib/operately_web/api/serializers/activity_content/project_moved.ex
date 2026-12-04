defimpl OperatelyWeb.Api.Serializable, for: Operately.Activities.Content.ProjectMoved do
  alias OperatelyWeb.Api.Serializer
  alias OperatelyWeb.Api.Serializers.Activity

  def serialize(content, level: :essential) do
    %{
      project: Serializer.serialize(content["project"], level: :essential),
      old_space: Activity.serialize_space(content["old_space"]),
      new_space: Activity.serialize_space(content["new_space"])
    }
  end
end
