defimpl OperatelyWeb.Api.Serializable, for: Operately.Activities.Content.ProjectGoalDisconnection do
  alias OperatelyWeb.Api.Serializer
  alias OperatelyWeb.Api.Serializers.Activity

  def serialize(content, level: :essential) do
    %{
      project: Serializer.serialize(content["project"], level: :essential),
      goal: Activity.serialize_goal(content["goal"])
    }
  end
end
