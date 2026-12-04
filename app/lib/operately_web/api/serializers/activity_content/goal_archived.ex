defimpl OperatelyWeb.Api.Serializable, for: Operately.Activities.Content.GoalArchived do
  alias OperatelyWeb.Api.Serializers.Activity

  def serialize(content, level: :essential) do
    %{
      goal: Activity.serialize_goal(content["goal"])
    }
  end
end
