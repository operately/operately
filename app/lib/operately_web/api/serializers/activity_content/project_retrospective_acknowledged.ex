defimpl OperatelyWeb.Api.Serializable, for: Operately.Activities.Content.ProjectRetrospectiveAcknowledged do
  alias OperatelyWeb.Api.Serializer

  def serialize(content, level: :essential) do
    %{
      project_id: OperatelyWeb.Paths.project_id(content["project"]),
      retrospective_id: content["retrospective"] && OperatelyWeb.Paths.project_retrospective_id(content["retrospective"]),
      project: Serializer.serialize(content["project"], level: :essential),
      retrospective: Serializer.serialize(content["retrospective"], level: :essential)
    }
  end
end
