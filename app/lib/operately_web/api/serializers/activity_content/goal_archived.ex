defimpl OperatelyWeb.Api.Serializable, for: Operately.Activities.Content.GoalArchived do
  alias OperatelyWeb.Api.Serializers.Activity

  def serialize(content, level: :essential) do
    %{
      goal: Activity.goal_reference(content["goal"])
    }
  end
end
