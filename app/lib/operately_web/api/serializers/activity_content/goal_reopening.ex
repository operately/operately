defimpl OperatelyWeb.Api.Serializable, for: Operately.Activities.Content.GoalReopening do
  alias OperatelyWeb.Api.Serializer

  def serialize(content, level: :essential) do
    %{
      goal: Serializer.serialize(content["goal"])
    }
  end
end
