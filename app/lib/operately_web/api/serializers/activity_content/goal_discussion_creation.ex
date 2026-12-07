defimpl OperatelyWeb.Api.Serializable, for: Operately.Activities.Content.GoalDiscussionCreation do
  alias OperatelyWeb.Api.Serializer

  def serialize(content, level: :essential) do
    %{
      discussion: Serializer.serialize(content["discussion"]),
      goal: Serializer.serialize(content["goal"])
    }
  end
end
