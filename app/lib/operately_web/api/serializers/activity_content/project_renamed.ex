defimpl OperatelyWeb.Api.Serializable, for: Operately.Activities.Content.ProjectRenamed do
  alias OperatelyWeb.Api.Serializer

  def serialize(content, level: :essential) do
    %{
      project: Serializer.serialize(content["project"], level: :essential),
      new_name: content["new_name"],
      old_name: content["old_name"]
    }
  end
end
