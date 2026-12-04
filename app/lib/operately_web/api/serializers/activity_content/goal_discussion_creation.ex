defimpl OperatelyWeb.Api.Serializable, for: Operately.Activities.Content.GoalDiscussionCreation do
  alias OperatelyWeb.Api.Serializer
  alias OperatelyWeb.Api.Serializers.Activity

  def serialize(content, level: :essential) do
    %{
      discussion: Serializer.serialize(content["discussion"]),
      goal: Activity.serialize_goal(content["goal"])
    }
  end
end
